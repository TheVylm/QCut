cmake_minimum_required(VERSION 3.22)
project(qcut_core LANGUAGES CXX)

add_library(qcut_core SHARED qcut_core.cpp)
target_compile_features(qcut_core PRIVATE cxx_std_17)
set_target_properties(qcut_core PROPERTIES CXX_VISIBILITY_PRESET hidden)

set(QCUT_FFMPEG_ROOT "" CACHE PATH "Target-specific LGPL FFmpeg prefix")
if(QCUT_FFMPEG_ROOT)
    target_compile_definitions(qcut_core PRIVATE QCUT_HAS_FFMPEG)
    target_include_directories(qcut_core PRIVATE "${QCUT_FFMPEG_ROOT}/include")
    foreach(component avformat avcodec avutil)
        find_library(QCUT_${component}_LIBRARY NAMES "${component}"
            PATHS "${QCUT_FFMPEG_ROOT}/lib" NO_DEFAULT_PATH REQUIRED)
        target_link_libraries(qcut_core PRIVATE "${QCUT_${component}_LIBRARY}")
    endforeach()
endif()
