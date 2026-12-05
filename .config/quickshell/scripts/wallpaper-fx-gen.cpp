// wallpaper-fx-gen.cpp — Fast native transition map & optional silhouette generator
//
// Builds:
//   1. Pixel Colony (contagion) maps: 8-connected Dijkstra over multi-octave
//      value noise + per-cell grain, rank-normalized to 16-bit RGB PNGs.
//      Zero external ML dependencies; runs in ~10-20 ms per map.
//   2. Subject Outline (silhouette) maps: consumes a foreground probability
//      mask (generated via an optional lightweight ONNX model through system
//      libonnxruntime.so.1, or a pre-existing mask) and produces signed-distance,
//      inward fill, dual-pen contour stroke, and noise-warped outward reveal maps.
//
// Commands:
//   wallpaper-fx-gen spread [--density N] [--no-renew]
//   wallpaper-fx-gen outline <image> [--model PATH] [--force]
//   wallpaper-fx-gen select <image> [--mode auto|colony|outline|random]
//                                   [--density N] [--no-block] [--timeout-ms MS]
//                                   [--model PATH]
//   wallpaper-fx-gen warm [dir] [--model PATH]

#include <opencv2/core.hpp>
#include <opencv2/geometry/2d.hpp>
#include <opencv2/imgcodecs.hpp>
#include <opencv2/imgproc.hpp>
#include <onnxruntime/onnxruntime_c_api.h>

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <dirent.h>
#include <dlfcn.h>
#include <errno.h>
#include <fcntl.h>
#include <fstream>
#include <functional>
#include <iomanip>
#include <iostream>
#include <limits>
#include <numeric>
#include <queue>
#include <random>
#include <set>
#include <signal.h>
#include <sstream>
#include <string>
#include <sys/file.h>
#include <sys/stat.h>
#include <sys/time.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>
#include <vector>

namespace {

constexpr int kSpreadW = 480;
constexpr int kSpreadH = 300;
constexpr int kPoolSize = 12;
constexpr int kFieldMaxSide = 1024;
constexpr float kSdRange = 16.0f;
constexpr float kWideDist = 48.0f;

std::string homeDir() {
    const char* h = std::getenv("HOME");
    return h ? std::string(h) : std::string("/tmp");
}

std::string cacheDir() {
    const char* env = std::getenv("WALLFX_CACHE_DIR");
    if (env && *env) return std::string(env);
    return homeDir() + "/.cache/wallpaper-fx";
}

std::string modelDir() {
    const char* env = std::getenv("WALLFX_MODEL_DIR");
    if (env && *env) return std::string(env);
    return homeDir() + "/.local/share/wallpaper-fx/models";
}

std::string ignoreFilePath() {
    return homeDir() + "/.config/quickshell/data/wallpaper-fx-ignore.txt";
}

bool ensureDir(const std::string& path) {
    if (path.empty()) return false;
    std::string cur;
    for (size_t i = 0; i < path.size(); ++i) {
        cur += path[i];
        if (path[i] == '/' || i + 1 == path.size()) {
            if (cur == "/") continue;
            if (mkdir(cur.c_str(), 0755) != 0 && errno != EEXIST) {
                return false;
            }
        }
    }
    return true;
}

bool fileExists(const std::string& p) {
    struct stat st {};
    return stat(p.c_str(), &st) == 0 && S_ISREG(st.st_mode);
}

std::string realPathOf(const std::string& p) {
    char* rp = realpath(p.c_str(), nullptr);
    if (!rp) return p;
    std::string out(rp);
    free(rp);
    return out;
}

std::string baseNameOf(const std::string& p) {
    size_t pos = p.find_last_of('/');
    return (pos == std::string::npos) ? p : p.substr(pos + 1);
}

bool atomicWritePng(const std::string& dest, const cv::Mat& bgr) {
    std::string tmp = dest + "." + std::to_string(getpid()) + ".tmp.png";
    if (!cv::imwrite(tmp, bgr)) {
        unlink(tmp.c_str());
        return false;
    }
    if (rename(tmp.c_str(), dest.c_str()) != 0) {
        unlink(tmp.c_str());
        return false;
    }
    return true;
}

bool atomicWriteText(const std::string& dest, const std::string& text) {
    std::string tmp = dest + "." + std::to_string(getpid()) + ".tmp";
    {
        std::ofstream ofs(tmp, std::ios::out | std::ios::trunc);
        if (!ofs) return false;
        ofs << text;
        if (!ofs.good()) {
            unlink(tmp.c_str());
            return false;
        }
    }
    if (rename(tmp.c_str(), dest.c_str()) != 0) {
        unlink(tmp.c_str());
        return false;
    }
    return true;
}

std::string imageCacheKey(const std::string& imgPath) {
    std::string rp = realPathOf(imgPath);
    struct stat st {};
    uint64_t sz = 0, mt = 0;
    if (stat(rp.c_str(), &st) == 0) {
        sz = static_cast<uint64_t>(st.st_size);
        mt = static_cast<uint64_t>(st.st_mtime);
    }
    std::string keyInput = rp + "|" + std::to_string(sz) + "|" + std::to_string(mt);
    // Double 64-bit FNV-1a with distinct seeds for a 16-byte (32-hex) collision-resistant key
    uint64_t h1 = 14695981039346656037ULL;
    uint64_t h2 = 1099511628211ULL ^ 0x9e3779b97f4a7c15ULL;
    for (unsigned char c : keyInput) {
        h1 ^= c;
        h1 *= 1099511628211ULL;
        h2 = (h2 ^ c) * 1099511628211ULL + 0x517cc1b727220a95ULL;
    }
    std::ostringstream oss;
    oss << std::hex << std::setfill('0') << std::setw(16) << h1 << std::setw(16) << h2;
    return oss.str();
}

// Smoothstep-interpolated 2D value noise in [0, 1]
cv::Mat valueNoise(std::mt19937_64& rng, int w, int h, double scale) {
    scale = std::max(1.0, scale);
    int nx = static_cast<int>(w / scale) + 3;
    int ny = static_cast<int>(h / scale) + 3;
    std::uniform_real_distribution<float> dist(0.0f, 1.0f);
    cv::Mat lat(ny, nx, CV_32F);
    for (int y = 0; y < ny; ++y) {
        float* row = lat.ptr<float>(y);
        for (int x = 0; x < nx; ++x) row[x] = dist(rng);
    }
    cv::Mat out(h, w, CV_32F);
    for (int y = 0; y < h; ++y) {
        double ys = y / scale;
        int iy = static_cast<int>(ys);
        float fy = static_cast<float>(ys - iy);
        fy = fy * fy * (3.0f - 2.0f * fy);
        const float* r0 = lat.ptr<float>(iy);
        const float* r1 = lat.ptr<float>(iy + 1);
        float* dst = out.ptr<float>(y);
        for (int x = 0; x < w; ++x) {
            double xs = x / scale;
            int ix = static_cast<int>(xs);
            float fx = static_cast<float>(xs - ix);
            fx = fx * fx * (3.0f - 2.0f * fx);
            float top = r0[ix] * (1.0f - fx) + r0[ix + 1] * fx;
            float bot = r1[ix] * (1.0f - fx) + r1[ix + 1] * fx;
            dst[x] = top * (1.0f - fy) + bot * fy;
        }
    }
    return out;
}

// Encode a [0..1] float field into 16-bit across G (high) and B (low) of BGR Mat
// (OpenCV writes BGR, so channel index 2=R, 1=G, 0=B; without alpha channel!)
cv::Mat encodeGB16(const cv::Mat& f01, const cv::Mat* redChannel = nullptr) {
    cv::Mat bgr(f01.rows, f01.cols, CV_8UC3, cv::Scalar(0, 0, 0));
    for (int y = 0; y < f01.rows; ++y) {
        const float* src = f01.ptr<float>(y);
        const uint8_t* rptr = redChannel ? redChannel->ptr<uint8_t>(y) : nullptr;
        cv::Vec3b* dst = bgr.ptr<cv::Vec3b>(y);
        for (int x = 0; x < f01.cols; ++x) {
            float v = std::clamp(src[x], 0.0f, 1.0f);
            uint16_t q = static_cast<uint16_t>(std::lround(v * 65535.0f));
            dst[x][0] = static_cast<uint8_t>(q & 0xFF);        // B = low
            dst[x][1] = static_cast<uint8_t>((q >> 8) & 0xFF); // G = high
            dst[x][2] = rptr ? rptr[x] : 0;                    // R = optional
        }
    }
    return bgr;
}

// ───────────────────────────── Pixel Colony (Spread) ─────────────────────────────

bool generateSpreadPair(const std::string& fieldPath, const std::string& smoothPath,
                        int density, uint64_t seed) {
    const int w = kSpreadW;
    const int h = kSpreadH;
    const int N = w * h;
    std::mt19937_64 rng(seed);
    auto randRange = [&](double lo, double hi) {
        return std::uniform_real_distribution<double>(lo, hi)(rng);
    };

    cv::Mat n1 = valueNoise(rng, w, h, randRange(24.0, 72.0));
    cv::Mat n2 = valueNoise(rng, w, h, randRange(8.0, 22.0));
    cv::Mat n3 = valueNoise(rng, w, h, randRange(2.2, 6.0));

    double expK = randRange(5.0, 8.8);
    double grainAmp = randRange(0.16, 0.62);
    std::uniform_real_distribution<float> u01(0.0f, 1.0f);

    std::vector<float> cost(N);
    for (int y = 0; y < h; ++y) {
        const float* p1 = n1.ptr<float>(y);
        const float* p2 = n2.ptr<float>(y);
        const float* p3 = n3.ptr<float>(y);
        for (int x = 0; x < w; ++x) {
            float n = 0.52f * p1[x] + 0.30f * p2[x] + 0.18f * p3[x];
            cost[y * w + x] = 0.12f + std::exp(static_cast<float>(expK) * (n - 0.5f))
                              + static_cast<float>(grainAmp) * u01(rng);
        }
    }

    int dClamped = std::clamp(density, 3, 24);
    int jitter = std::max(1, dClamped / 3);
    int numSeeds = std::clamp(
        static_cast<int>(std::uniform_int_distribution<int>(dClamped - jitter, dClamped + jitter)(rng)),
        3, 28);

    const float INF = std::numeric_limits<float>::infinity();
    std::vector<float> arrival(N, INF);
    using Node = std::pair<float, int>;
    std::priority_queue<Node, std::vector<Node>, std::greater<Node>> pq;

    float maxStart = std::sqrt(static_cast<float>(N)) * 0.12f;
    for (int s = 0; s < numSeeds; ++s) {
        int sx = static_cast<int>(randRange(0.05, 0.95) * w);
        int sy = static_cast<int>(randRange(0.06, 0.94) * h);
        sx = std::clamp(sx, 0, w - 1);
        sy = std::clamp(sy, 0, h - 1);
        int idx = sy * w + sx;
        float t0 = static_cast<float>(randRange(0.0, maxStart));
        if (t0 < arrival[idx]) {
            arrival[idx] = t0;
            pq.push({t0, idx});
        }
    }

    static constexpr int dx[8] = {-1, 1, 0, 0, -1, 1, -1, 1};
    static constexpr int dy[8] = {0, 0, -1, 1, -1, -1, 1, 1};
    static constexpr float stepLen[8] = {1.0f, 1.0f, 1.0f, 1.0f, 1.41421356f, 1.41421356f, 1.41421356f, 1.41421356f};

    while (!pq.empty()) {
        auto [t, idx] = pq.top();
        pq.pop();
        if (t > arrival[idx]) continue;
        int x = idx % w;
        int y = idx / w;
        float ci = cost[idx];
        for (int k = 0; k < 8; ++k) {
            int nx = x + dx[k];
            int ny = y + dy[k];
            if (static_cast<unsigned>(nx) >= static_cast<unsigned>(w) ||
                static_cast<unsigned>(ny) >= static_cast<unsigned>(h)) {
                continue;
            }
            int j = ny * w + nx;
            float cand = t + 0.5f * (ci + cost[j]) * stepLen[k];
            if (cand < arrival[j]) {
                arrival[j] = cand;
                pq.push({cand, j});
            }
        }
    }

    // Rank-normalize arrival times so covered screen area grows smoothly
    std::vector<int> order(N);
    std::iota(order.begin(), order.end(), 0);
    std::stable_sort(order.begin(), order.end(), [&](int a, int b) {
        return arrival[a] < arrival[b];
    });

    cv::Mat rank01(h, w, CV_32F);
    cv::Mat fieldBgr(h, w, CV_8UC3, cv::Scalar(0, 0, 0));
    const double denom = static_cast<double>(std::max(1, N - 1));
    for (int r = 0; r < N; ++r) {
        int idx = order[r];
        int y = idx / w;
        int x = idx % w;
        float v = static_cast<float>(r / denom);
        rank01.at<float>(y, x) = v;
        uint16_t q = static_cast<uint16_t>(std::lround(v * 65535.0f));
        // Encode 16-bit arrival in R (high) and G (low) -> OpenCV BGR channels [2]=R, [1]=G
        fieldBgr.at<cv::Vec3b>(y, x) = cv::Vec3b(0, static_cast<uint8_t>(q & 0xFF), static_cast<uint8_t>((q >> 8) & 0xFF));
    }

    cv::Mat smooth;
    cv::GaussianBlur(rank01, smooth, cv::Size(0, 0), 2.5, 2.5, cv::BORDER_REPLICATE);
    cv::Mat smoothBgr = encodeGB16(smooth, nullptr);

    return atomicWritePng(fieldPath, fieldBgr) && atomicWritePng(smoothPath, smoothBgr);
}

std::pair<std::string, std::string> getSpreadPair(int density, bool allowRenew, uint64_t explicitSeed = 0) {
    std::string dir = cacheDir() + "/spread";
    ensureDir(dir);
    std::random_device rd;
    std::mt19937_64 rng(explicitSeed ? explicitSeed : (static_cast<uint64_t>(rd()) ^ (static_cast<uint64_t>(getpid()) << 16)));
    int slot = static_cast<int>(rng() % kPoolSize);
    std::string fPath = dir + "/spread-" + std::to_string(slot) + "-d" + std::to_string(density) + ".png";
    std::string sPath = dir + "/spread-" + std::to_string(slot) + "-d" + std::to_string(density) + "-smooth.png";

    if (!fileExists(fPath) || !fileExists(sPath) || explicitSeed != 0) {
        if (!generateSpreadPair(fPath, sPath, density, explicitSeed ? explicitSeed : rng())) {
            return {"", ""};
        }
    }

    if (allowRenew && explicitSeed == 0) {
        uint64_t nextSeed = rng();
        pid_t pid = fork();
        if (pid == 0) {
            int nullFd = open("/dev/null", O_RDWR);
            if (nullFd >= 0) {
                dup2(nullFd, 0);
                dup2(nullFd, 1);
                dup2(nullFd, 2);
                if (nullFd > 2) close(nullFd);
            }
            setsid();
            sleep(3);
            generateSpreadPair(fPath, sPath, density, nextSeed);
            _exit(0);
        }
    }
    return {fPath, sPath};
}

// ───────────────────────────── Optional ONNX Subject Extraction ─────────────────────────────

std::string findOnnxModel(const std::string& explicitModel) {
    if (!explicitModel.empty()) {
        return fileExists(explicitModel) ? explicitModel : "";
    }
    const char* envModel = std::getenv("WALLFX_MODEL");
    if (envModel && *envModel && fileExists(envModel)) {
        return std::string(envModel);
    }
    std::string dir = modelDir();
    static const char* kPreferred[] = {
        "isnet-anime.onnx",
        "silueta.onnx",
        "isnet-general-use.onnx",
        "u2net.onnx",
        "u2netp.onnx",
    };
    for (const char* name : kPreferred) {
        std::string p = dir + "/" + name;
        if (fileExists(p)) return p;
    }
    DIR* d = opendir(dir.c_str());
    if (d) {
        struct dirent* ent;
        while ((ent = readdir(d)) != nullptr) {
            std::string fn(ent->d_name);
            if (fn.size() > 5 && fn.substr(fn.size() - 5) == ".onnx") {
                std::string p = dir + "/" + fn;
                if (fileExists(p)) {
                    closedir(d);
                    return p;
                }
            }
        }
        closedir(d);
    }
    return "";
}

bool runOnnxSegmentation(const cv::Mat& bgrImg, const std::string& modelPath, cv::Mat& outMask01) {
    void* lib = dlopen("libonnxruntime.so.1", RTLD_LAZY);
    if (!lib) lib = dlopen("libonnxruntime.so", RTLD_LAZY);
    if (!lib) return false;

    using GetApiBaseFn = const OrtApiBase* (*)(void);
    auto getApiBase = reinterpret_cast<GetApiBaseFn>(dlsym(lib, "OrtGetApiBase"));
    if (!getApiBase) {
        dlclose(lib);
        return false;
    }
    const OrtApi* ort = getApiBase()->GetApi(ORT_API_VERSION);
    if (!ort) {
        dlclose(lib);
        return false;
    }

    auto check = [&](OrtStatus* st) -> bool {
        if (!st) return true;
        ort->ReleaseStatus(st);
        return false;
    };

    OrtEnv* env = nullptr;
    OrtSessionOptions* opts = nullptr;
    OrtSession* session = nullptr;
    OrtAllocator* alloc = nullptr;
    OrtMemoryInfo* memInfo = nullptr;
    OrtValue* inputTensor = nullptr;
    OrtValue* outputTensor = nullptr;
    char* inputName = nullptr;
    char* outputName = nullptr;
    OrtTypeInfo* inTypeInfo = nullptr;

    auto cleanup = [&]() {
        if (inputName && alloc) { auto* st = ort->AllocatorFree(alloc, inputName); if (st) ort->ReleaseStatus(st); }
        if (outputName && alloc) { auto* st = ort->AllocatorFree(alloc, outputName); if (st) ort->ReleaseStatus(st); }
        if (inTypeInfo) ort->ReleaseTypeInfo(inTypeInfo);
        if (outputTensor) ort->ReleaseValue(outputTensor);
        if (inputTensor) ort->ReleaseValue(inputTensor);
        if (memInfo) ort->ReleaseMemoryInfo(memInfo);
        if (session) ort->ReleaseSession(session);
        if (opts) ort->ReleaseSessionOptions(opts);
        if (env) ort->ReleaseEnv(env);
        dlclose(lib);
    };

    if (!check(ort->CreateEnv(ORT_LOGGING_LEVEL_ERROR, "wallpaper-fx", &env))) { cleanup(); return false; }
    if (!check(ort->CreateSessionOptions(&opts))) { cleanup(); return false; }
    if (!check(ort->SetIntraOpNumThreads(opts, 4))) { cleanup(); return false; }
    if (!check(ort->SetSessionGraphOptimizationLevel(opts, ORT_ENABLE_BASIC))) { cleanup(); return false; }
    if (!check(ort->CreateSession(env, modelPath.c_str(), opts, &session))) { cleanup(); return false; }
    if (!check(ort->GetAllocatorWithDefaultOptions(&alloc))) { cleanup(); return false; }
    if (!check(ort->SessionGetInputName(session, 0, alloc, &inputName))) { cleanup(); return false; }
    if (!check(ort->SessionGetOutputName(session, 0, alloc, &outputName))) { cleanup(); return false; }

    int modelH = 320, modelW = 320;
    if (check(ort->SessionGetInputTypeInfo(session, 0, &inTypeInfo)) && inTypeInfo) {
        const OrtTensorTypeAndShapeInfo* shapeInfo = nullptr;
        if (check(ort->CastTypeInfoToTensorInfo(inTypeInfo, &shapeInfo)) && shapeInfo) {
            size_t ndims = 0;
            if (check(ort->GetDimensionsCount(shapeInfo, &ndims)) && ndims == 4) {
                std::vector<int64_t> dims(4);
                if (check(ort->GetDimensions(shapeInfo, dims.data(), 4))) {
                    if (dims[2] > 0 && dims[3] > 0) {
                        modelH = static_cast<int>(dims[2]);
                        modelW = static_cast<int>(dims[3]);
                    }
                }
            }
        }
    }

    cv::Mat resized;
    cv::resize(bgrImg, resized, cv::Size(modelW, modelH), 0, 0, cv::INTER_AREA);
    cv::Mat rgb;
    cv::cvtColor(resized, rgb, cv::COLOR_BGR2RGB);

    std::string lowerName = baseNameOf(modelPath);
    std::transform(lowerName.begin(), lowerName.end(), lowerName.begin(), ::tolower);
    const bool isIsnet = lowerName.find("isnet") != std::string::npos;

    const float mean[3] = { isIsnet ? 0.5f : 0.485f, isIsnet ? 0.5f : 0.456f, isIsnet ? 0.5f : 0.406f };
    const float stdv[3] = { isIsnet ? 1.0f : 0.229f, isIsnet ? 1.0f : 0.224f, isIsnet ? 1.0f : 0.225f };

    const size_t plane = static_cast<size_t>(modelH) * static_cast<size_t>(modelW);
    std::vector<float> inputData(3 * plane);
    for (int y = 0; y < modelH; ++y) {
        const cv::Vec3b* row = rgb.ptr<cv::Vec3b>(y);
        for (int x = 0; x < modelW; ++x) {
            size_t idx = static_cast<size_t>(y) * modelW + x;
            inputData[0 * plane + idx] = (row[x][0] / 255.0f - mean[0]) / stdv[0];
            inputData[1 * plane + idx] = (row[x][1] / 255.0f - mean[1]) / stdv[1];
            inputData[2 * plane + idx] = (row[x][2] / 255.0f - mean[2]) / stdv[2];
        }
    }

    if (!check(ort->CreateCpuMemoryInfo(OrtArenaAllocator, OrtMemTypeDefault, &memInfo))) { cleanup(); return false; }
    int64_t inDims[4] = {1, 3, modelH, modelW};
    if (!check(ort->CreateTensorWithDataAsOrtValue(memInfo, inputData.data(), inputData.size() * sizeof(float),
                                                  inDims, 4, ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT, &inputTensor))) {
        cleanup();
        return false;
    }

    const char* inNames[1] = {inputName};
    const char* outNames[1] = {outputName};
    if (!check(ort->Run(session, nullptr, inNames, &inputTensor, 1, outNames, 1, &outputTensor))) {
        cleanup();
        return false;
    }

    float* outData = nullptr;
    if (!check(ort->GetTensorMutableData(outputTensor, reinterpret_cast<void**>(&outData))) || !outData) {
        cleanup();
        return false;
    }

    OrtTensorTypeAndShapeInfo* outShape = nullptr;
    int outH = modelH, outW = modelW;
    if (check(ort->GetTensorTypeAndShape(outputTensor, &outShape)) && outShape) {
        size_t nd = 0;
        if (check(ort->GetDimensionsCount(outShape, &nd)) && nd >= 2) {
            std::vector<int64_t> odims(nd);
            if (check(ort->GetDimensions(outShape, odims.data(), nd))) {
                outH = static_cast<int>(odims[nd - 2]);
                outW = static_cast<int>(odims[nd - 1]);
            }
        }
        ort->ReleaseTensorTypeAndShapeInfo(outShape);
    }

    cv::Mat rawMask(outH, outW, CV_32F, outData);
    double mn = 0.0, mx = 0.0;
    cv::minMaxLoc(rawMask, &mn, &mx);
    cv::Mat normMask;
    if (mn < -0.05 || mx > 1.05) {
        // Apply sigmoid if model outputs raw logits
        cv::exp(-rawMask, normMask);
        normMask = 1.0f / (1.0f + normMask);
    } else {
        normMask = rawMask.clone();
        cv::threshold(normMask, normMask, 1.0, 1.0, cv::THRESH_TRUNC);
        cv::max(normMask, 0.0, normMask);
    }

    cv::resize(normMask, outMask01, bgrImg.size(), 0, 0, cv::INTER_LINEAR);
    cleanup();
    return true;
}

// ───────────────────────────── Outline Field Builder ─────────────────────────────

bool isIgnoredWallpaper(const std::string& imgPath) {
    std::ifstream ifs(ignoreFilePath());
    if (!ifs) return false;
    std::string base = baseNameOf(imgPath);
    std::string rp = realPathOf(imgPath);
    std::string line;
    while (std::getline(ifs, line)) {
        size_t a = line.find_first_not_of(" \t\r\n");
        if (a == std::string::npos) continue;
        size_t b = line.find_last_not_of(" \t\r\n");
        std::string s = line.substr(a, b - a + 1);
        if (s.empty() || s[0] == '#') continue;
        if (s == base || s == imgPath || s == rp) return true;
    }
    return false;
}

bool readMetaOk(const std::string& metaPath, bool& outOk) {
    std::ifstream ifs(metaPath);
    if (!ifs) return false;
    std::string content((std::istreambuf_iterator<char>(ifs)), std::istreambuf_iterator<char>());
    if (content.find("\"ok\":true") != std::string::npos || content.find("\"ok\": true") != std::string::npos) {
        outOk = true;
        return true;
    }
    if (content.find("\"ok\":false") != std::string::npos || content.find("\"ok\": false") != std::string::npos) {
        outOk = false;
        return true;
    }
    return false;
}

// Returns: 0 = success (fieldOut, lineOut set), 1 = no clear subject, 2 = unavailable/error
int buildOutlineMaps(const std::string& imgPath, const std::string& explicitModel, bool force,
                     bool cacheOnly, std::string& fieldOut, std::string& lineOut) {
    if (!fileExists(imgPath)) return 2;
    if (isIgnoredWallpaper(imgPath)) return 1;

    std::string dir = cacheDir() + "/outline";
    ensureDir(dir);
    std::string key = imageCacheKey(imgPath);
    std::string base = dir + "/" + key;
    std::string metaPath = base + ".json";
    std::string fPath = base + "-field.png";
    std::string lPath = base + "-line.png";
    std::string mPath = base + "-mask.png";

    bool cachedOk = false;
    if (!force && readMetaOk(metaPath, cachedOk)) {
        if (!cachedOk) return 1;
        if (fileExists(fPath) && fileExists(lPath)) {
            fieldOut = fPath;
            lineOut = lPath;
            return 0;
        }
    }
    if (cacheOnly) return 2;

    std::string lockPath = base + ".lock";
    int lockFd = open(lockPath.c_str(), O_CREAT | O_RDWR, 0644);
    if (lockFd >= 0) flock(lockFd, LOCK_EX);
    auto releaseLock = [&]() {
        if (lockFd >= 0) {
            flock(lockFd, LOCK_UN);
            close(lockFd);
        }
    };

    if (!force && readMetaOk(metaPath, cachedOk)) {
        if (!cachedOk) { releaseLock(); return 1; }
        if (fileExists(fPath) && fileExists(lPath)) {
            fieldOut = fPath;
            lineOut = lPath;
            releaseLock();
            return 0;
        }
    }

    cv::Mat img = cv::imread(imgPath, cv::IMREAD_COLOR);
    if (img.empty()) {
        releaseLock();
        return 2;
    }
    int maxDim = std::max(img.cols, img.rows);
    if (maxDim > kFieldMaxSide) {
        double s = static_cast<double>(kFieldMaxSide) / maxDim;
        cv::resize(img, img, cv::Size(std::max(1, static_cast<int>(std::lround(img.cols * s))),
                                      std::max(1, static_cast<int>(std::lround(img.rows * s)))),
                   0, 0, cv::INTER_AREA);
    }

    cv::Mat mask01;
    if (!force && fileExists(mPath)) {
        cv::Mat raw = cv::imread(mPath, cv::IMREAD_GRAYSCALE);
        if (!raw.empty()) {
            if (raw.size() != img.size()) cv::resize(raw, raw, img.size(), 0, 0, cv::INTER_LINEAR);
            raw.convertTo(mask01, CV_32F, 1.0 / 255.0);
        }
    }

    if (mask01.empty()) {
        const char* noSeg = std::getenv("WALLFX_NO_SEGMENTATION");
        if (noSeg && std::string(noSeg) == "1") {
            releaseLock();
            return 2;
        }
        std::string modelPath = findOnnxModel(explicitModel);
        if (modelPath.empty()) {
            releaseLock();
            return 2;
        }
        if (!runOnnxSegmentation(img, modelPath, mask01) || mask01.empty()) {
            releaseLock();
            return 2;
        }
        cv::Mat maskU8;
        mask01.convertTo(maskU8, CV_8U, 255.0);
        atomicWritePng(mPath, maskU8);
    }

    const int w = mask01.cols;
    const int h = mask01.rows;
    const int totalPx = w * h;

    cv::Mat bin(h, w, CV_8U);
    int unsureCount = 0;
    for (int y = 0; y < h; ++y) {
        const float* mp = mask01.ptr<float>(y);
        uint8_t* bp = bin.ptr<uint8_t>(y);
        for (int x = 0; x < w; ++x) {
            float v = mp[x];
            bp[x] = (v > 0.5f) ? 1 : 0;
            if (v > 0.15f && v < 0.85f) ++unsureCount;
        }
    }

    // Remove tiny stray foreground specks
    cv::Mat labels, stats, centroids;
    int nComp = cv::connectedComponentsWithStats(bin, labels, stats, centroids, 8, CV_32S);
    std::vector<uint8_t> keep(nComp, 0);
    int minArea = static_cast<int>(0.002 * totalPx);
    int fgPixels = 0;
    for (int i = 1; i < nComp; ++i) {
        int area = stats.at<int>(i, cv::CC_STAT_AREA);
        if (area >= minArea) {
            keep[i] = 1;
            fgPixels += area;
        }
    }
    for (int y = 0; y < h; ++y) {
        const int* lp = labels.ptr<int>(y);
        uint8_t* bp = bin.ptr<uint8_t>(y);
        for (int x = 0; x < w; ++x) {
            bp[x] = keep[lp[x]];
        }
    }

    double cover = static_cast<double>(fgPixels) / std::max(1, totalPx);
    double unsure = static_cast<double>(unsureCount) / std::max(1, totalPx);
    bool ok = (cover >= 0.035 && cover <= 0.72 && unsure <= 0.09);

    auto writeMeta = [&](bool isOk) {
        std::ostringstream oss;
        oss << "{\"img\":\"" << realPathOf(imgPath) << "\",\"ok\":" << (isOk ? "true" : "false")
            << ",\"cover\":" << std::fixed << std::setprecision(3) << cover
            << ",\"unsure\":" << unsure << ",\"w\":" << w << ",\"h\":" << h << "}\n";
        atomicWriteText(metaPath, oss.str());
    };

    if (!ok) {
        writeMeta(false);
        releaseLock();
        return 1;
    }

    // Signed distance transform
    cv::Mat invBin = 1 - bin;
    cv::Mat din, dout;
    cv::distanceTransform(bin, din, cv::DIST_L2, 5);
    cv::distanceTransform(invBin, dout, cv::DIST_L2, 5);
    cv::Mat sd = dout - din;

    // 99th percentile of interior depth for normalized inward fill
    std::vector<float> insideDepths;
    insideDepths.reserve(fgPixels);
    for (int y = 0; y < h; ++y) {
        const uint8_t* bp = bin.ptr<uint8_t>(y);
        const float* dp = din.ptr<float>(y);
        for (int x = 0; x < w; ++x) {
            if (bp[x]) insideDepths.push_back(dp[x]);
        }
    }
    float p99 = 1.0f;
    if (!insideDepths.empty()) {
        size_t idx99 = std::min(insideDepths.size() - 1, static_cast<size_t>(insideDepths.size() * 0.99));
        std::nth_element(insideDepths.begin(), insideDepths.begin() + idx99, insideDepths.end());
        p99 = std::max(1.0f, insideDepths[idx99]);
    }

    // Outward reveal order: noise-warped distance outside the silhouette, rank-normalized
    uint64_t imgSeed = std::stoull(key.substr(0, 16), nullptr, 16);
    std::mt19937_64 rng(imgSeed);
    cv::Mat nA = valueNoise(rng, w, h, std::max(4.0, w / 9.0));
    cv::Mat nB = valueNoise(rng, w, h, std::max(2.0, w / 28.0));

    struct OutPt { float val; int idx; };
    std::vector<OutPt> outPts;
    outPts.reserve(totalPx - fgPixels);
    float diagScale = 0.08f * static_cast<float>(std::max(w, h));
    for (int y = 0; y < h; ++y) {
        const uint8_t* bp = bin.ptr<uint8_t>(y);
        const float* dp = dout.ptr<float>(y);
        const float* ap = nA.ptr<float>(y);
        const float* b2p = nB.ptr<float>(y);
        for (int x = 0; x < w; ++x) {
            if (!bp[x]) {
                float noise = 0.6f * ap[x] + 0.4f * b2p[x];
                float warped = dp[x] * (0.75f + 0.5f * noise) + noise * diagScale;
                outPts.push_back({warped, y * w + x});
            }
        }
    }
    std::stable_sort(outPts.begin(), outPts.end(), [](const OutPt& a, const OutPt& b) {
        return a.val < b.val;
    });
    cv::Mat orderMat(h, w, CV_32F, cv::Scalar(0.0f));
    const double outDenom = static_cast<double>(std::max<size_t>(1, outPts.size() - 1));
    for (size_t i = 0; i < outPts.size(); ++i) {
        int idx = outPts[i].idx;
        orderMat.at<float>(idx / w, idx % w) = static_cast<float>(i / outDenom);
    }

    // Contour stroke parameterization (dual pens starting at top of each contour)
    std::vector<std::vector<cv::Point>> contours;
    cv::findContours(bin, contours, cv::RETR_LIST, cv::CHAIN_APPROX_NONE);
    cv::Mat edgeInv(h, w, CV_8U, cv::Scalar(1));
    cv::Mat paramAt(h, w, CV_32F, cv::Scalar(0.0f));
    bool hasEdges = false;
    const double minContArea = 0.0008 * totalPx;

    for (const auto& c : contours) {
        if (c.size() < 40 || std::abs(cv::contourArea(c)) < minContArea) continue;
        size_t n = c.size();
        std::vector<float> s(n, 0.0f);
        double totalLen = 0.0;
        int topIdx = 0;
        for (size_t i = 0; i < n; ++i) {
            if (c[i].y < c[topIdx].y) topIdx = static_cast<int>(i);
            const cv::Point& p0 = c[i];
            const cv::Point& p1 = c[(i + 1) % n];
            s[i] = static_cast<float>(totalLen);
            totalLen += std::hypot(static_cast<double>(p1.x - p0.x), static_cast<double>(p1.y - p0.y));
        }
        if (totalLen < 1.0) continue;
        float sTop = s[topIdx];
        for (size_t i = 0; i < n; ++i) {
            int x = c[i].x;
            int y = c[i].y;
            float shifted = std::fmod(s[i] - sTop + static_cast<float>(totalLen), static_cast<float>(totalLen));
            float p = std::min(shifted, static_cast<float>(totalLen) - shifted) / (static_cast<float>(totalLen) * 0.5f);
            if (x <= 1 || x >= w - 2 || y <= 1 || y >= h - 2) p = -1.0f;
            edgeInv.at<uint8_t>(y, x) = 0;
            paramAt.at<float>(y, x) = p;
            hasEdges = true;
        }
    }

    cv::Mat lineParamU8(h, w, CV_8U, cv::Scalar(0));
    if (hasEdges) {
        cv::Mat dummyDist, pixelLabels;
        cv::distanceTransform(edgeInv, dummyDist, pixelLabels, cv::DIST_L2, 5, cv::DIST_LABEL_PIXEL);
        std::vector<float> table(1, 0.0f);
        for (int y = 0; y < h; ++y) {
            const uint8_t* eip = edgeInv.ptr<uint8_t>(y);
            const float* pp = paramAt.ptr<float>(y);
            for (int x = 0; x < w; ++x) {
                if (eip[x] == 0) table.push_back(pp[x]);
            }
        }
        for (int y = 0; y < h; ++y) {
            const float* sdp = sd.ptr<float>(y);
            const int* lp = pixelLabels.ptr<int>(y);
            uint8_t* outp = lineParamU8.ptr<uint8_t>(y);
            for (int x = 0; x < w; ++x) {
                if (std::abs(sdp[x]) < kSdRange) {
                    int lbl = lp[x];
                    float v = (lbl > 0 && static_cast<size_t>(lbl) < table.size()) ? table[lbl] : -1.0f;
                    if (v >= 0.0f) {
                        outp[x] = static_cast<uint8_t>(std::clamp(static_cast<int>(std::lround(v * 255.0f)), 1, 255));
                    }
                }
            }
        }
    }

    // Pack field.png (BGR: B = signed distance, G = inward fill, R = wide outside distance)
    cv::Mat fieldBgr(h, w, CV_8UC3);
    for (int y = 0; y < h; ++y) {
        const float* dop = dout.ptr<float>(y);
        const float* dip = din.ptr<float>(y);
        const float* sdp = sd.ptr<float>(y);
        cv::Vec3b* dst = fieldBgr.ptr<cv::Vec3b>(y);
        for (int x = 0; x < w; ++x) {
            uint8_t r = static_cast<uint8_t>(std::clamp(std::lround((dop[x] / kWideDist) * 255.0f), 0L, 255L));
            uint8_t g = static_cast<uint8_t>(std::clamp(std::lround((dip[x] / p99) * 255.0f), 0L, 255L));
            uint8_t b = static_cast<uint8_t>(std::clamp(std::lround(((sdp[x] + kSdRange) / (2.0f * kSdRange)) * 255.0f), 0L, 255L));
            dst[x] = cv::Vec3b(b, g, r);
        }
    }

    cv::Mat smoothOrder;
    cv::GaussianBlur(orderMat, smoothOrder, cv::Size(0, 0), 4.0, 4.0, cv::BORDER_REPLICATE);
    cv::Mat lineBgr = encodeGB16(smoothOrder, &lineParamU8);

    if (!atomicWritePng(fPath, fieldBgr) || !atomicWritePng(lPath, lineBgr)) {
        releaseLock();
        return 2;
    }

    writeMeta(true);
    fieldOut = fPath;
    lineOut = lPath;
    releaseLock();
    return 0;
}

// ───────────────────────────── Commands ─────────────────────────────

void sigAlarmHandler(int) {
    _exit(124);
}

bool isImageExt(const std::string& name) {
    auto pos = name.find_last_of('.');
    if (pos == std::string::npos) return false;
    std::string ext = name.substr(pos);
    std::transform(ext.begin(), ext.end(), ext.begin(), ::tolower);
    return ext == ".jpg" || ext == ".jpeg" || ext == ".png" || ext == ".webp";
}

int cmdSpread(int argc, char** argv) {
    int density = 9;
    bool renew = true;
    uint64_t seed = 0;
    for (int i = 0; i < argc; ++i) {
        std::string a = argv[i];
        if (a == "--density" && i + 1 < argc) density = std::stoi(argv[++i]);
        else if (a == "--no-renew") renew = false;
        else if (a == "--seed" && i + 1 < argc) seed = std::stoull(argv[++i]);
    }
    auto [f, s] = getSpreadPair(density, renew, seed);
    if (f.empty() || s.empty()) return 1;
    std::cout << f << " " << s << "\n";
    return 0;
}

int cmdOutline(int argc, char** argv) {
    if (argc < 1) return 2;
    std::string img = argv[0];
    std::string model;
    bool force = false;
    for (int i = 1; i < argc; ++i) {
        std::string a = argv[i];
        if (a == "--model" && i + 1 < argc) model = argv[++i];
        else if (a == "--force") force = true;
    }
    std::string f, l;
    int rc = buildOutlineMaps(img, model, force, false, f, l);
    if (rc != 0) return rc;
    std::cout << f << " " << l << "\n";
    return 0;
}

int cmdSelect(int argc, char** argv) {
    if (argc < 1) return 2;
    std::string img = argv[0];
    std::string mode = "auto";
    std::string model;
    int density = 9;
    bool noBlock = false;
    int timeoutMs = 1500;

    for (int i = 1; i < argc; ++i) {
        std::string a = argv[i];
        if (a == "--mode" && i + 1 < argc) mode = argv[++i];
        else if (a == "--density" && i + 1 < argc) density = std::stoi(argv[++i]);
        else if (a == "--no-block") noBlock = true;
        else if (a == "--timeout-ms" && i + 1 < argc) timeoutMs = std::stoi(argv[++i]);
        else if (a == "--model" && i + 1 < argc) model = argv[++i];
    }

    if (mode != "colony" && !isIgnoredWallpaper(img)) {
        std::string f, l;
        // 1. Always try zero-latency cache first
        int rc = buildOutlineMaps(img, model, false, true, f, l);
        // 2. If uncached and blocking within timeout is allowed, compute if model exists
        if (rc == 2 && !noBlock && !findOnnxModel(model).empty() && timeoutMs > 0) {
            pid_t child = fork();
            if (child == 0) {
                signal(SIGALRM, sigAlarmHandler);
                struct itimerval it {};
                it.it_value.tv_sec = timeoutMs / 1000;
                it.it_value.tv_usec = (timeoutMs % 1000) * 1000;
                setitimer(ITIMER_REAL, &it, nullptr);
                std::string cf, cl;
                int crc = buildOutlineMaps(img, model, false, false, cf, cl);
                _exit(crc);
            } else if (child > 0) {
                int status = 0;
                if (waitpid(child, &status, 0) > 0 && WIFEXITED(status) && WEXITSTATUS(status) == 0) {
                    rc = buildOutlineMaps(img, model, false, true, f, l);
                }
            }
        }
        if (rc == 0) {
            bool useOutline = true;
            if (mode == "random") {
                std::random_device rd;
                useOutline = (rd() % 2) == 0;
            }
            if (useOutline) {
                std::cout << "outline " << f << " " << l << "\n";
                return 0;
            }
        }
    }

    auto [sf, ss] = getSpreadPair(density, true, 0);
    if (sf.empty() || ss.empty()) return 1;
    std::cout << "colony " << sf << " " << ss << "\n";
    return 0;
}

int cmdWarm(int argc, char** argv) {
    std::string dir;
    std::string model;
    int density = 9;
    for (int i = 0; i < argc; ++i) {
        std::string a = argv[i];
        if (a == "--model" && i + 1 < argc) model = argv[++i];
        else if (a == "--density" && i + 1 < argc) density = std::stoi(argv[++i]);
        else if (dir.empty()) dir = a;
    }

    ensureDir(cacheDir());
    std::string lockPath = cacheDir() + "/.warm.lock";
    int fd = open(lockPath.c_str(), O_CREAT | O_RDWR, 0644);
    if (fd >= 0 && flock(fd, LOCK_EX | LOCK_NB) != 0) {
        close(fd);
        return 0; // Another warm job is already running
    }

    // Ensure spread pool is warm
    std::string sdir = cacheDir() + "/spread";
    ensureDir(sdir);
    std::random_device rd;
    std::mt19937_64 rng(rd());
    for (int k = 0; k < kPoolSize; ++k) {
        std::string fPath = sdir + "/spread-" + std::to_string(k) + "-d" + std::to_string(density) + ".png";
        std::string sPath = sdir + "/spread-" + std::to_string(k) + "-d" + std::to_string(density) + "-smooth.png";
        if (!fileExists(fPath) || !fileExists(sPath)) {
            generateSpreadPair(fPath, sPath, density, rng());
        }
    }

    if (!dir.empty() && !findOnnxModel(model).empty()) {
        DIR* d = opendir(dir.c_str());
        if (d) {
            std::vector<std::string> files;
            struct dirent* ent;
            while ((ent = readdir(d)) != nullptr) {
                std::string fn(ent->d_name);
                if (isImageExt(fn)) files.push_back(dir + "/" + fn);
            }
            closedir(d);
            std::sort(files.begin(), files.end());
            for (const auto& p : files) {
                std::string f, l;
                int rc = buildOutlineMaps(p, model, false, false, f, l);
                std::cout << (rc == 0 ? "outline " : (rc == 1 ? "colony  " : "skip    "))
                          << baseNameOf(p) << std::endl;
            }
        }
    }

    if (fd >= 0) {
        flock(fd, LOCK_UN);
        close(fd);
    }
    return 0;
}

} // namespace

int main(int argc, char** argv) {
    if (argc < 2) {
        std::cerr << "Usage: wallpaper-fx-gen <spread|outline|select|warm> [args...]\n";
        return 2;
    }
    std::string cmd = argv[1];
    if (cmd == "spread") return cmdSpread(argc - 2, argv + 2);
    if (cmd == "outline") return cmdOutline(argc - 2, argv + 2);
    if (cmd == "select") return cmdSelect(argc - 2, argv + 2);
    if (cmd == "warm") return cmdWarm(argc - 2, argv + 2);
    std::cerr << "Unknown command: " << cmd << "\n";
    return 2;
}
