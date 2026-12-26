cmake_minimum_required(VERSION 3.22.1)
project(lokara_llama C CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)

include(FetchContent)

# Pin verified official llama.cpp v1.2.0 release (published 2026-12-16).
set(BUILD_SHARED_LIBS OFF CACHE BOOL "" FORCE)
set(LLAMA_BUILD_COMMON OFF CACHE BOOL "" FORCE)
set(LLAMA_BUILD_TESTS OFF CACHE BOOL "" FORCE)
set(LLAMA_BUILD_TOOLS OFF CACHE BOOL "" FORCE)
set(LLAMA_BUILD_EXAMPLES OFF CACHE BOOL "" FORCE)
set(LLAMA_BUILD_SERVER OFF CACHE BOOL "" FORCE)
set(LLAMA_BUILD_APP OFF CACHE BOOL "" FORCE)
set(LLAMA_BUILD_UI OFF CACHE BOOL "" FORCE)
set(LLAMA_USE_PREBUILT_UI OFF CACHE BOOL "" FORCE)
set(LLAMA_BUILD_MTMD OFF CACHE BOOL "" FORCE)
set(LLAMA_OPENSSL OFF CACHE BOOL "" FORCE)
set(LLAMA_SUBPROCESS OFF CACHE BOOL "" FORCE)
set(LLAMA_TESTS_INSTALL OFF CACHE BOOL "" FORCE)
set(LLAMA_TOOLS_INSTALL OFF CACHE BOOL "" FORCE)
set(LLAMA_ALL_WARNINGS OFF CACHE BOOL "" FORCE)

# Rock-solid Android arm64 CPU backend (NEON) across Galaxy A54/Mali/Adreno.
set(GGML_OPENMP OFF CACHE BOOL "" FORCE)
set(GGML_VULKAN OFF CACHE BOOL "" FORCE)
set(GGML_CUDA OFF CACHE BOOL "" FORCE)
set(GGML_METAL OFF CACHE BOOL "" FORCE)
set(GGML_NATIVE OFF CACHE BOOL "" FORCE)

FetchContent_Declare(
    llama_cpp
    GIT_REPOSITORY https://github.com/ggml-org/llama.cpp.git
    GIT_TAG v1.2.0
    GIT_SHALLOW TRUE
)
FetchContent_MakeAvailable(llama_cpp)

add_library(
    lokara_llama
    SHARED
    LokaraLlamaBridge.cpp
)

target_include_directories(
    lokara_llama
    PRIVATE
    ${llama_cpp_SOURCE_DIR}/include
    ${llama_cpp_SOURCE_DIR}/ggml/include
)

find_library(log-lib log)

target_link_libraries(
    lokara_llama
    PRIVATE
    llama
    ggml
    ${log-lib}
)

target_link_options(lokara_llama PRIVATE "-Wl,-z,max-page-size=16384")

# Optional native alibaba/MNN 3.2.0 SD 1.5 diffusion JNI bridge.
# Built automatically in CI after libMNN.so is compiled & cached.
set(LOKARA_MNN_DIR "$ENV{LOKARA_MNN_DIR}")
set(LOKARA_MNN_SO "${CMAKE_CURRENT_SOURCE_DIR}/../jniLibs/arm64-v8a/libMNN.so")
if(LOKARA_MNN_DIR AND EXISTS "${LOKARA_MNN_DIR}/include/diffusion/diffusion.hpp" AND EXISTS "${LOKARA_MNN_SO}")
    message(STATUS "Enabling lokara_mnn_diffusion using ${LOKARA_MNN_DIR}")
    add_library(mnn_prebuilt SHARED IMPORTED)
    set_target_properties(mnn_prebuilt PROPERTIES IMPORTED_LOCATION "${LOKARA_MNN_SO}")

    add_library(
        lokara_mnn_diffusion
        SHARED
        LokaraMnnBridge.cpp
    )
    target_include_directories(
        lokara_mnn_diffusion
        PRIVATE
        "${LOKARA_MNN_DIR}/include"
    )
    target_link_libraries(
        lokara_mnn_diffusion
        PRIVATE
        mnn_prebuilt
        ${log-lib}
    )
    target_link_options(lokara_mnn_diffusion PRIVATE "-Wl,-z,max-page-size=16384")
else()
    message(STATUS "LOKARA_MNN_DIR not configured or libMNN.so absent; skipping lokara_mnn_diffusion")
endif()
