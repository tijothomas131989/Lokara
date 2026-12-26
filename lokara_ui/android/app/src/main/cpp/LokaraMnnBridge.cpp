#include <jni.h>
#include <android/log.h>

#include <memory>
#include <string>
#include <exception>
#include <functional>

#include "diffusion/diffusion.hpp"

#define LOG_TAG "LokaraMnnDiffusion"
#define LOGI(...) __android_log_print(ANDROID_LOG_INFO, LOG_TAG, __VA_ARGS__)
#define LOGE(...) __android_log_print(ANDROID_LOG_ERROR, LOG_TAG, __VA_ARGS__)

namespace {

std::string jstring_to_std(JNIEnv* env, jstring js) {
    if (!js) return {};
    const char* chars = env->GetStringUTFChars(js, nullptr);
    if (!chars) return {};
    std::string out(chars);
    env->ReleaseStringUTFChars(js, chars);
    return out;
}

} // namespace

extern "C" JNIEXPORT jboolean JNICALL
Java_com_lokara_studio_LokaraMnnRuntime_nativeRunDiffusion(
    JNIEnv* env,
    jclass /* clazz */,
    jstring jModelDir,
    jstring jPrompt,
    jstring jOutputPath,
    jint steps,
    jint seed,
    jobject callback
) {
    const std::string modelDir = jstring_to_std(env, jModelDir);
    const std::string prompt = jstring_to_std(env, jPrompt);
    const std::string outputPath = jstring_to_std(env, jOutputPath);

    if (modelDir.empty() || prompt.empty() || outputPath.empty()) {
        LOGE("nativeRunDiffusion called with empty argument");
        return JNI_FALSE;
    }

    jmethodID onProgressMid = nullptr;
    if (callback != nullptr) {
        jclass cbClass = env->GetObjectClass(callback);
        if (cbClass != nullptr) {
            onProgressMid = env->GetMethodID(cbClass, "onProgress", "(I)V");
            if (env->ExceptionCheck()) {
                env->ExceptionClear();
                onProgressMid = nullptr;
            }
            env->DeleteLocalRef(cbClass);
        }
    }

    auto notifyProgress = [env, callback, onProgressMid](int pct) {
        if (callback == nullptr || onProgressMid == nullptr) return;
        const int clamped = pct < 0 ? 0 : (pct > 100 ? 100 : pct);
        env->CallVoidMethod(callback, onProgressMid, static_cast<jint>(clamped));
        if (env->ExceptionCheck()) {
            env->ExceptionClear();
        }
    };

    try {
        const int safeSteps = steps < 1 ? 4 : (steps > 40 ? 40 : static_cast<int>(steps));
        const int safeSeed = static_cast<int>(seed);
        LOGI("Creating MNN SD 1.5 diffusion engine (memoryMode=0, CPU, steps=%d, seed=%d)",
             safeSteps, safeSeed);

        // memoryMode = 0 frees text_encoder before UNet and releases VAE right after decode
        // so 6-8 GB Android phones stay well under LMK pressure.
        std::unique_ptr<MNN::DIFFUSION::Diffusion> diffusion(
            MNN::DIFFUSION::Diffusion::createDiffusion(
                modelDir,
                MNN::DIFFUSION::STABLE_DIFFUSION_1_5,
                MNN_FORWARD_CPU,
                0
            )
        );
        if (!diffusion) {
            LOGE("Diffusion::createDiffusion returned null");
            return JNI_FALSE;
        }

        notifyProgress(2);
        if (!diffusion->load()) {
            LOGE("Diffusion::load() failed for %s", modelDir.c_str());
            return JNI_FALSE;
        }
        notifyProgress(8);

        const bool ok = diffusion->run(
            prompt,
            outputPath,
            safeSteps,
            safeSeed,
            [&notifyProgress](int pct) {
                notifyProgress(pct);
            }
        );
        LOGI("Diffusion::run finished ok=%d -> %s", ok ? 1 : 0, outputPath.c_str());
        return ok ? JNI_TRUE : JNI_FALSE;
    } catch (const std::exception& ex) {
        LOGE("MNN diffusion exception: %s", ex.what());
        return JNI_FALSE;
    } catch (...) {
        LOGE("MNN diffusion unknown native exception");
        return JNI_FALSE;
    }
}
