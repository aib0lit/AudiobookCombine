#define NOMINMAX
#include <windows.h>
#include <onnxruntime_cxx_api.h>

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <fstream>
#include <iomanip>
#include <iostream>
#include <sstream>
#include <string>
#include <vector>

static std::wstring Utf8ToWide(const std::string& s) {
    if (s.empty()) return L"";
    int n = MultiByteToWideChar(CP_UTF8, 0, s.c_str(), (int)s.size(), nullptr, 0);
    std::wstring w(n, 0);
    MultiByteToWideChar(CP_UTF8, 0, s.c_str(), (int)s.size(), &w[0], n);
    return w;
}

static bool LoadWav16Mono(const std::string& path, std::vector<float>& out) {
    std::ifstream f(Utf8ToWide(path), std::ios::binary);
    if (!f) return false;

    char riff[12];
    if (!f.read(riff, 12)) return false;
    if (std::string(riff, 4) != "RIFF" || std::string(riff + 8, 4) != "WAVE") return false;

    uint16_t audioFmt = 0, channels = 0, bitsPerSample = 0;
    bool gotFmt = false, gotData = false;
    std::vector<int16_t> pcm;

    while (f && !gotData) {
        char id[4];
        uint32_t sz = 0;
        if (!f.read(id, 4) || !f.read(reinterpret_cast<char*>(&sz), 4)) break;
        std::string chunkId(id, 4);

        if (chunkId == "fmt ") {
            std::vector<char> buf(sz);
            if (!f.read(buf.data(), sz)) return false;
            if (sz >= 16) {
                audioFmt      = *reinterpret_cast<uint16_t*>(buf.data() + 0);
                channels      = *reinterpret_cast<uint16_t*>(buf.data() + 2);
                bitsPerSample = *reinterpret_cast<uint16_t*>(buf.data() + 14);
                gotFmt = true;
            }
        } else if (chunkId == "data") {
            if (!gotFmt || audioFmt != 1 || bitsPerSample != 16 || channels < 1) return false;
            size_t count = sz / 2;
            pcm.resize(count);
            if (!f.read(reinterpret_cast<char*>(pcm.data()), sz)) return false;
            gotData = true;
        } else {
            f.seekg(sz + (sz & 1), std::ios::cur);
        }
    }

    if (!gotData || pcm.empty()) return false;

    out.clear();
    if (channels == 1) {
        out.reserve(pcm.size());
        for (int16_t s : pcm) out.push_back(static_cast<float>(s) / 32768.0f);
    } else {
        size_t frames = pcm.size() / channels;
        out.reserve(frames);
        for (size_t i = 0; i < frames; ++i) {
            float sum = 0.0f;
            for (uint16_t c = 0; c < channels; ++c) sum += pcm[i * channels + c];
            out.push_back((sum / channels) / 32768.0f);
        }
    }

    // Pad very short clips (< 0.25s at 16kHz) so wav2vec2 conv layers don't fail
    if (out.size() < 4000) out.resize(4000, 0.0f);
    // Cap at 30 seconds to avoid huge RAM spikes
    if (out.size() > 480000) out.resize(480000);
    return true;
}

static std::vector<float> RunModel3(Ort::Session& sess, const std::vector<float>& audio, int targetOutIdx = -1) {
    Ort::AllocatorWithDefaultOptions alloc;
    auto inName = sess.GetInputNameAllocated(0, alloc);
    const char* inNames[] = { inName.get() };

    size_t numOut = sess.GetOutputCount();
    std::vector<Ort::AllocatedStringPtr> outPtrs;
    std::vector<const char*> outNames;
    for (size_t i = 0; i < numOut; ++i) {
        outPtrs.push_back(sess.GetOutputNameAllocated(i, alloc));
        outNames.push_back(outPtrs.back().get());
    }

    int64_t shape[2] = { 1, static_cast<int64_t>(audio.size()) };
    Ort::MemoryInfo memInfo = Ort::MemoryInfo::CreateCpu(OrtArenaAllocator, OrtMemTypeDefault);
    Ort::Value inTensor = Ort::Value::CreateTensor<float>(
        memInfo, const_cast<float*>(audio.data()), audio.size(), shape, 2);

    auto outputs = sess.Run(Ort::RunOptions{nullptr}, inNames, &inTensor, 1, outNames.data(), numOut);

    // Pick requested output or first output with 3 float elements
    for (size_t i = 0; i < outputs.size(); ++i) {
        if (targetOutIdx >= 0 && (int)i != targetOutIdx) continue;
        auto info = outputs[i].GetTensorTypeAndShapeInfo();
        if (info.GetElementCount() == 3) {
            const float* data = outputs[i].GetTensorData<float>();
            return { data[0], data[1], data[2] };
        }
    }
    return {};
}

static std::string MapEmotion(float arousal, float dominance, float valence) {
    if (arousal > 0.72f && dominance > 0.65f && valence < 0.40f) return "angry";
    if (arousal > 0.78f && valence >= 0.62f) return "excited";
    if (arousal > 0.78f) return "shouting";
    if (arousal > 0.62f && valence > 0.58f) return "excited";
    if (arousal > 0.62f && valence < 0.38f) return "fearful";
    if (arousal < 0.35f && valence < 0.40f) return "sad";
    if (arousal < 0.30f) return "tired";
    if (valence > 0.62f) return "happy";
    return "neutral";
}

static void AnalyzeOne(const std::string& wavPath, Ort::Session* sessGender, Ort::Session* sessEmo, bool debug) {
    std::vector<float> audio;
    if (!LoadWav16Mono(wavPath, audio)) {
        std::cout << wavPath << "|M|neutral|ERR_WAV\n";
        return;
    }

    std::string gender = "M";
    std::string emo = "neutral";
    std::ostringstream dbg;

    if (sessGender) {
        auto g = RunModel3(*sessGender, audio);
        if (g.size() == 3) {
            // audeering wav2vec2-age-gender: [female, male, child]
            gender = (g[0] > g[1]) ? "F" : "M";
            if (debug) dbg << " g=[" << g[0] << "," << g[1] << "," << g[2] << "]";
        }
    }

    if (sessEmo) {
        auto e = RunModel3(*sessEmo, audio);
        if (e.size() == 3) {
            // audeering wav2vec2-emotion-msp-dim: [arousal, dominance, valence]
            emo = MapEmotion(e[0], e[1], e[2]);
            if (debug) dbg << " e=[" << e[0] << "," << e[1] << "," << e[2] << "]";
        }
    }

    std::cout << wavPath << "|" << gender << "|" << emo;
    if (debug) std::cout << "|" << dbg.str();
    std::cout << "\n" << std::flush;
}

int main(int argc, char** argv) {
    SetConsoleOutputCP(CP_UTF8);

    std::string genderModel, emoModel, wavPath, listPath;
    int threads = 4;
    bool debug = false;

    for (int i = 1; i < argc; ++i) {
        std::string a = argv[i];
        if (a == "--gender" && i + 1 < argc) genderModel = argv[++i];
        else if (a == "--emotion" && i + 1 < argc) emoModel = argv[++i];
        else if (a == "--wav" && i + 1 < argc) wavPath = argv[++i];
        else if (a == "--list" && i + 1 < argc) listPath = argv[++i];
        else if (a == "--threads" && i + 1 < argc) threads = std::max(1, std::stoi(argv[++i]));
        else if (a == "--debug") debug = true;
    }

    if (genderModel.empty() && emoModel.empty()) {
        std::cerr << "Usage: onnx_analyze --gender <model.onnx> [--emotion <model.onnx>] (--wav <file.wav> | --list <list.txt>) [--threads 4] [--debug]\n";
        return 1;
    }

    try {
        Ort::Env env(ORT_LOGGING_LEVEL_WARNING, "onnx_analyze");
        Ort::SessionOptions opts;
        opts.SetIntraOpNumThreads(threads);
        opts.SetGraphOptimizationLevel(GraphOptimizationLevel::ORT_ENABLE_ALL);

        std::unique_ptr<Ort::Session> sessGender, sessEmo;
        if (!genderModel.empty())
            sessGender = std::make_unique<Ort::Session>(env, Utf8ToWide(genderModel).c_str(), opts);
        if (!emoModel.empty())
            sessEmo = std::make_unique<Ort::Session>(env, Utf8ToWide(emoModel).c_str(), opts);

        if (!wavPath.empty()) {
            AnalyzeOne(wavPath, sessGender.get(), sessEmo.get(), debug);
        } else if (!listPath.empty()) {
            std::ifstream lf(Utf8ToWide(listPath));
            std::string line;
            while (std::getline(lf, line)) {
                while (!line.empty() && (line.back() == '\r' || line.back() == '\n')) line.pop_back();
                if (!line.empty()) AnalyzeOne(line, sessGender.get(), sessEmo.get(), debug);
            }
        } else {
            std::cerr << "Error: specify --wav or --list\n";
            return 2;
        }
    } catch (const std::exception& ex) {
        std::cerr << "ONNX ERROR: " << ex.what() << "\n";
        return 3;
    }
    return 0;
}