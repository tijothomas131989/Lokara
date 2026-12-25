#include <jni.h>
#include <android/log.h>
#include <unistd.h>

#include <atomic>
#include <chrono>
#include <cstdio>
#include <cstring>
#include <fstream>
#include <sstream>
#include <string>
#include <vector>

#include "llama.h"

#define LOG_TAG "LokaraLlama"
#define LOGI(...) __android_log_print(ANDROID_LOG_INFO, LOG_TAG, __VA_ARGS__)
#define LOGE(...) __android_log_print(ANDROID_LOG_ERROR, LOG_TAG, __VA_ARGS__)

namespace {

struct LokaraLlamaSession {
    llama_model * model = nullptr;
    llama_context * ctx = nullptr;
    const llama_vocab * vocab = nullptr;
    FILE * fp = nullptr;
    int32_t n_ctx = 4096;
    int32_t n_threads = 4;
    std::atomic<bool> cancel_flag{false};
};

std::atomic<bool> g_backend_initialized{false};

void ensure_backend() {
    bool expected = false;
    if (g_backend_initialized.compare_exchange_strong(expected, true)) {
        llama_backend_init();
        LOGI("llama.cpp backend initialized (v1.2.0)");
    }
}

long read_process_rss_mb() {
    std::ifstream status("/proc/self/status");
    std::string line;
    while (std::getline(status, line)) {
        if (line.rfind("VmRSS:", 0) == 0) {
            std::istringstream iss(line.substr(6));
            long kb = 0;
            iss >> kb;
            return kb / 1024L;
        }
    }
    return 0L;
}

std::string jstring_to_std(JNIEnv * env, jstring js) {
    if (js == nullptr) return "";
    const char * chars = env->GetStringUTFChars(js, nullptr);
    if (chars == nullptr) return "";
    std::string out(chars);
    env->ReleaseStringUTFChars(js, chars);
    return out;
}

std::string format_chat_prompt(
    const llama_model * model,
    const std::string & system_prompt,
    const std::string & user_prompt
) {
    const char * tmpl = llama_model_chat_template(model, nullptr);
    if (tmpl != nullptr && tmpl[0] != '\0') {
        llama_chat_message msgs[2];
        msgs[0] = {"system", system_prompt.c_str()};
        msgs[1] = {"user", user_prompt.c_str()};
        std::vector<char> buf(system_prompt.size() + user_prompt.size() + 1024, 0);
        int32_t n = llama_chat_apply_template(
            tmpl,
            msgs,
            2,
            true,
            buf.data(),
            static_cast<int32_t>(buf.size())
        );
        if (n > static_cast<int32_t>(buf.size())) {
            buf.resize(static_cast<size_t>(n) + 16, 0);
            n = llama_chat_apply_template(
                tmpl,
                msgs,
                2,
                true,
                buf.data(),
                static_cast<int32_t>(buf.size())
            );
        }
        if (n > 0) {
            return std::string(buf.data(), static_cast<size_t>(n));
        }
    }
    // Generic fallback when model lacks a built-in template.
    return "<|system|>\n" + system_prompt + "\n<|user|>\n" + user_prompt + "\n<|assistant|>\n";
}

LokaraLlamaSession * create_session(
    llama_model * model,
    FILE * owned_fp,
    int32_t n_ctx,
    int32_t n_threads
) {
    auto * session = new LokaraLlamaSession();
    session->model = model;
    session->fp = owned_fp;
    session->n_ctx = n_ctx > 256 ? n_ctx : 2048;
    session->n_threads = n_threads > 0 ? n_threads : 4;
    session->vocab = llama_model_get_vocab(model);

    llama_context_params cparams = llama_context_default_params();
    cparams.n_ctx = static_cast<uint32_t>(session->n_ctx);
    cparams.n_batch = 512;
    cparams.n_threads = session->n_threads;
    cparams.n_threads_batch = session->n_threads;

    session->ctx = llama_init_from_model(model, cparams);
    if (session->ctx == nullptr) {
        llama_model_free(model);
        if (session->fp != nullptr) {
            std::fclose(session->fp);
        }
        delete session;
        return nullptr;
    }
    return session;
}

} // namespace

extern "C" {

JNIEXPORT jlong JNICALL
Java_com_lokara_studio_LokaraLlamaRuntime_nativeLoadFromPath(
    JNIEnv * env,
    jobject /* thiz */,
    jstring jpath,
    jint n_ctx,
    jint n_threads
) {
    ensure_backend();
    const std::string path = jstring_to_std(env, jpath);
    if (path.empty()) {
        LOGE("Empty model path");
        return 0;
    }
    llama_model_params mparams = llama_model_default_params();
    mparams.n_gpu_layers = 0;
    mparams.load_mode = LLAMA_LOAD_MODE_MMAP;

    LOGI("Loading GGUF from path=%s ctx=%d threads=%d", path.c_str(), n_ctx, n_threads);
    llama_model * model = llama_model_load_from_file(path.c_str(), mparams);
    if (model == nullptr) {
        LOGE("Failed to load GGUF from path=%s", path.c_str());
        return 0;
    }
    auto * session = create_session(model, nullptr, n_ctx, n_threads);
    if (session == nullptr) {
        LOGE("Failed to create llama_context for path=%s", path.c_str());
        return 0;
    }
    return reinterpret_cast<jlong>(session);
}

JNIEXPORT jlong JNICALL
Java_com_lokara_studio_LokaraLlamaRuntime_nativeLoadFromFd(
    JNIEnv * /* env */,
    jobject /* thiz */,
    jint fd,
    jint n_ctx,
    jint n_threads
) {
    ensure_backend();
    if (fd < 0) {
        LOGE("Invalid fd=%d", fd);
        return 0;
    }
    const int dup_fd = dup(fd);
    if (dup_fd < 0) {
        LOGE("dup(%d) failed", fd);
        return 0;
    }
    FILE * fp = fdopen(dup_fd, "rb");
    if (fp == nullptr) {
        close(dup_fd);
        LOGE("fdopen failed for dup_fd=%d", dup_fd);
        return 0;
    }

    llama_model_params mparams = llama_model_default_params();
    mparams.n_gpu_layers = 0;
    mparams.load_mode = LLAMA_LOAD_MODE_MMAP;

    LOGI("Loading GGUF zero-copy from SAF fd=%d ctx=%d threads=%d", dup_fd, n_ctx, n_threads);
    llama_model * model = llama_model_load_from_file_ptr(fp, mparams);
    if (model == nullptr) {
        LOGE("Failed to load GGUF from SAF fd=%d", dup_fd);
        std::fclose(fp);
        return 0;
    }
    auto * session = create_session(model, fp, n_ctx, n_threads);
    if (session == nullptr) {
        LOGE("Failed to create llama_context for SAF fd=%d", dup_fd);
        return 0;
    }
    return reinterpret_cast<jlong>(session);
}

JNIEXPORT jint JNICALL
Java_com_lokara_studio_LokaraLlamaRuntime_nativeGenerate(
    JNIEnv * env,
    jobject /* thiz */,
    jlong handle,
    jstring jsystem,
    jstring juser,
    jstring jgrammar,
    jint max_tokens,
    jfloat temperature,
    jobject callback
) {
    auto * session = reinterpret_cast<LokaraLlamaSession *>(handle);
    if (session == nullptr || session->ctx == nullptr || session->vocab == nullptr) {
        return -1;
    }
    session->cancel_flag.store(false);

    const std::string sys = jstring_to_std(env, jsystem);
    const std::string usr = jstring_to_std(env, juser);
    const std::string grammar = jstring_to_std(env, jgrammar);
    const std::string prompt = format_chat_prompt(session->model, sys, usr);

    jmethodID on_token = nullptr;
    if (callback != nullptr) {
        jclass cls = env->GetObjectClass(callback);
        on_token = env->GetMethodID(cls, "onToken", "(Ljava/lang/String;I)V");
    }

    // Clear KV cache cleanly between sequential requests.
    llama_memory_clear(llama_get_memory(session->ctx), true);

    const int32_t est_cap = static_cast<int32_t>(prompt.size()) + 16;
    std::vector<llama_token> tokens(static_cast<size_t>(est_cap));
    int32_t n_prompt = llama_tokenize(
        session->vocab,
        prompt.c_str(),
        static_cast<int32_t>(prompt.size()),
        tokens.data(),
        est_cap,
        true,
        true
    );
    if (n_prompt < 0) {
        tokens.resize(static_cast<size_t>(-n_prompt) + 16);
        n_prompt = llama_tokenize(
            session->vocab,
            prompt.c_str(),
            static_cast<int32_t>(prompt.size()),
            tokens.data(),
            static_cast<int32_t>(tokens.size()),
            true,
            true
        );
    }
    if (n_prompt <= 0) {
        LOGE("Tokenization failed: n_prompt=%d", n_prompt);
        return -2;
    }
    tokens.resize(static_cast<size_t>(n_prompt));

    if (n_prompt >= session->n_ctx - 32) {
        LOGE("Prompt too large for ctx=%d (tokens=%d)", session->n_ctx, n_prompt);
        return -3;
    }

    // Build sampler chain with optional GBNF grammar for guaranteed valid JSON.
    auto sparams = llama_sampler_chain_default_params();
    llama_sampler * smpl = llama_sampler_chain_init(sparams);
    if (!grammar.empty()) {
        llama_sampler * grm = llama_sampler_init_grammar(session->vocab, grammar.c_str(), "root");
        if (grm != nullptr) {
            llama_sampler_chain_add(smpl, grm);
        } else {
            LOGE("Warning: failed to initialize GBNF grammar; falling back to unconstrained sampling");
        }
    }
    llama_sampler_chain_add(smpl, llama_sampler_init_top_p(0.92f, 1));
    llama_sampler_chain_add(smpl, llama_sampler_init_temp(temperature > 0.0f ? temperature : 0.35f));
    llama_sampler_chain_add(smpl, llama_sampler_init_dist(LLAMA_DEFAULT_SEED));

    llama_batch_ext * batch = llama_batch_ext_init(session->ctx);
    if (batch == nullptr) {
        llama_sampler_free(smpl);
        return -4;
    }

    // Process prompt in chunks of 256 tokens so large rosters stay responsive and cancellable.
    const int32_t chunk_size = 256;
    llama_pos cur_pos = 0;
    for (int32_t offset = 0; offset < n_prompt; offset += chunk_size) {
        if (session->cancel_flag.load()) {
            llama_batch_ext_free(batch);
            llama_sampler_free(smpl);
            return 1; // cancelled
        }
        llama_batch_ext_clear(batch);
        const int32_t end = (offset + chunk_size < n_prompt) ? (offset + chunk_size) : n_prompt;
        for (int32_t i = offset; i < end; ++i) {
            const int32_t idx = llama_batch_ext_add_token(batch, 0, tokens[static_cast<size_t>(i)]);
            if (idx < 0) {
                llama_batch_ext_free(batch);
                llama_sampler_free(smpl);
                return -5;
            }
            const llama_pos p = cur_pos++;
            llama_batch_ext_set_pos(batch, idx, &p);
            if (i == n_prompt - 1) {
                llama_batch_ext_set_output_logits(batch, idx, true);
            }
        }
        if (llama_process(session->ctx, LLAMA_PROCESS_TYPE_DECODE, batch) != 0) {
            LOGE("Prompt decode failed at offset=%d", offset);
            llama_batch_ext_free(batch);
            llama_sampler_free(smpl);
            return -6;
        }
    }

    const int32_t limit = max_tokens > 0 ? max_tokens : 1024;
    int32_t generated = 0;
    char piece_buf[512];

    for (int32_t i = 0; i < limit; ++i) {
        if (session->cancel_flag.load()) {
            llama_batch_ext_free(batch);
            llama_sampler_free(smpl);
            return 1; // cancelled
        }
        if (cur_pos >= session->n_ctx - 4) {
            break;
        }

        const llama_token next_tok = llama_sampler_sample(smpl, session->ctx, -1);
        if (llama_vocab_is_eog(session->vocab, next_tok)) {
            break;
        }

        const int32_t n_bytes = llama_token_to_piece(
            session->vocab,
            next_tok,
            piece_buf,
            static_cast<int32_t>(sizeof(piece_buf)),
            0,
            false
        );
        if (n_bytes > 0 && on_token != nullptr) {
            std::string piece(piece_buf, static_cast<size_t>(n_bytes));
            jstring jpiece = env->NewStringUTF(piece.c_str());
            if (jpiece != nullptr) {
                env->CallVoidMethod(callback, on_token, jpiece, generated);
                env->DeleteLocalRef(jpiece);
                if (env->ExceptionCheck()) {
                    env->ExceptionClear();
                    break;
                }
            }
        }
        generated++;

        llama_batch_ext_clear(batch);
        const int32_t idx = llama_batch_ext_add_token(batch, 0, next_tok);
        if (idx < 0) break;
        const llama_pos p = cur_pos++;
        llama_batch_ext_set_pos(batch, idx, &p);
        llama_batch_ext_set_output_logits(batch, idx, true);
        if (llama_process(session->ctx, LLAMA_PROCESS_TYPE_DECODE, batch) != 0) {
            LOGE("Generation decode failed at step=%d", i);
            break;
        }
    }

    llama_batch_ext_free(batch);
    llama_sampler_free(smpl);
    LOGI("Generated %d tokens cleanly (RSS=%ld MB)", generated, read_process_rss_mb());
    return 0;
}

JNIEXPORT void JNICALL
Java_com_lokara_studio_LokaraLlamaRuntime_nativeCancel(
    JNIEnv * /* env */,
    jobject /* thiz */,
    jlong handle
) {
    auto * session = reinterpret_cast<LokaraLlamaSession *>(handle);
    if (session != nullptr) {
        session->cancel_flag.store(true);
    }
}

JNIEXPORT void JNICALL
Java_com_lokara_studio_LokaraLlamaRuntime_nativeUnload(
    JNIEnv * /* env */,
    jobject /* thiz */,
    jlong handle
) {
    auto * session = reinterpret_cast<LokaraLlamaSession *>(handle);
    if (session == nullptr) return;
    if (session->ctx != nullptr) {
        llama_free(session->ctx);
        session->ctx = nullptr;
    }
    if (session->model != nullptr) {
        llama_model_free(session->model);
        session->model = nullptr;
    }
    if (session->fp != nullptr) {
        std::fclose(session->fp);
        session->fp = nullptr;
    }
    delete session;
    LOGI("Model unloaded cleanly (RSS=%ld MB)", read_process_rss_mb());
}

JNIEXPORT jlong JNICALL
Java_com_lokara_studio_LokaraLlamaRuntime_nativeGetProcessRssMb(
    JNIEnv * /* env */,
    jobject /* thiz */
) {
    return static_cast<jlong>(read_process_rss_mb());
}

} // extern "C"
