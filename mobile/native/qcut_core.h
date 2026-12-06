#ifndef QCUT_CORE_H
#define QCUT_CORE_H

#include <stdint.h>

#if defined(_WIN32)
#define QCUT_API __declspec(dllexport)
#else
#define QCUT_API __attribute__((visibility("default"), used))
#endif

#ifdef __cplusplus
extern "C" {
#endif

QCUT_API int32_t qcut_abi_version(void);
QCUT_API int32_t qcut_valid_range(int64_t in_ms, int64_t out_ms, int64_t source_ms);
QCUT_API int32_t qcut_can_split(int64_t in_ms, int64_t out_ms, int64_t point_ms, int64_t min_ms);
QCUT_API int32_t qcut_has_ffmpeg(void);
QCUT_API int64_t qcut_probe_duration_ms(const char* path);

#ifdef __cplusplus
}
#endif

#endif
