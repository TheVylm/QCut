#include "qcut_core.h"

#ifdef QCUT_HAS_FFMPEG
extern "C" {
#include <libavformat/avformat.h>
}
#endif

extern "C" int32_t qcut_abi_version() {
    return 1;
}

extern "C" int32_t qcut_valid_range(int64_t in_ms, int64_t out_ms, int64_t source_ms) {
    return 0 <= in_ms && in_ms < out_ms && out_ms <= source_ms;
}

extern "C" int32_t qcut_can_split(int64_t in_ms, int64_t out_ms, int64_t point_ms, int64_t min_ms) {
    if (in_ms < 0 || min_ms <= 0 || point_ms <= in_ms || point_ms >= out_ms) {
        return 0;
    }
    return point_ms - in_ms >= min_ms && out_ms - point_ms >= min_ms;
}

extern "C" int32_t qcut_has_ffmpeg() {
#ifdef QCUT_HAS_FFMPEG
    return 1;
#else
    return 0;
#endif
}

extern "C" int64_t qcut_probe_duration_ms(const char* path) {
#ifdef QCUT_HAS_FFMPEG
    AVFormatContext* format = nullptr;
    if (path == nullptr || avformat_open_input(&format, path, nullptr, nullptr) < 0) {
        return -1;
    }
    const bool known = avformat_find_stream_info(format, nullptr) >= 0 && format->duration >= 0;
    const int64_t duration = known ? format->duration / 1000 : -1;
    avformat_close_input(&format);
    return duration;
#else
    (void)path;
    return -1;
#endif
}
