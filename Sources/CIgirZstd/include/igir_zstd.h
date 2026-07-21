#ifndef IGIR_ZSTD_H
#define IGIR_ZSTD_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct igir_zstd_compressor igir_zstd_compressor;
typedef struct igir_zstd_decompressor igir_zstd_decompressor;

const char* igir_zstd_version(void);

igir_zstd_compressor* igir_zstd_compressor_create(int level, int threads);
void igir_zstd_compressor_destroy(igir_zstd_compressor* compressor);

uint8_t* igir_zstd_compressor_compress(
    igir_zstd_compressor* compressor,
    const uint8_t* input,
    size_t input_len,
    size_t* out_len,
    const char** error_msg);

uint8_t* igir_zstd_compressor_end(
    igir_zstd_compressor* compressor,
    size_t* out_len,
    const char** error_msg);

uint8_t* igir_zstd_compress_non_threaded(
    const uint8_t* input,
    size_t input_len,
    int level,
    size_t* out_len,
    const char** error_msg);

igir_zstd_decompressor* igir_zstd_decompressor_create(void);
void igir_zstd_decompressor_destroy(igir_zstd_decompressor* decompressor);

uint8_t* igir_zstd_decompressor_decompress(
    igir_zstd_decompressor* decompressor,
    const uint8_t* input,
    size_t input_len,
    size_t* out_len,
    const char** error_msg);

uint8_t* igir_zstd_decompressor_end(
    igir_zstd_decompressor* decompressor,
    size_t* out_len,
    const char** error_msg);

void igir_zstd_free(void* ptr);

#ifdef __cplusplus
}
#endif

#endif
