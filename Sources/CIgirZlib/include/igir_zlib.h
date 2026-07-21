#ifndef IGIR_ZLIB_H
#define IGIR_ZLIB_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct igir_zlib_deflater igir_zlib_deflater;
typedef struct igir_zlib_inflater igir_zlib_inflater;

enum {
    IGIR_Z_NO_FLUSH = 0,
    IGIR_Z_SYNC_FLUSH = 2,
    IGIR_Z_FULL_FLUSH = 3,
    IGIR_Z_FINISH = 4,
};

const char* igir_zlib_version(void);

igir_zlib_deflater* igir_zlib_deflater_create(int level);
void igir_zlib_deflater_destroy(igir_zlib_deflater* deflater);

/// Compress a chunk. Returns newly allocated buffer; caller must free with igir_zlib_free.
/// Sets *out_len to output length. Returns NULL on error; *error_msg set if non-NULL.
uint8_t* igir_zlib_deflater_compress(
    igir_zlib_deflater* deflater,
    const uint8_t* input,
    size_t input_len,
    int flush,
    size_t* out_len,
    const char** error_msg);

/// Finalize compression. Returns newly allocated buffer; caller must free.
uint8_t* igir_zlib_deflater_end(
    igir_zlib_deflater* deflater,
    size_t* out_len,
    const char** error_msg);

void igir_zlib_deflater_dispose(igir_zlib_deflater* deflater);

igir_zlib_inflater* igir_zlib_inflater_create(void);
void igir_zlib_inflater_destroy(igir_zlib_inflater* inflater);

/// Decompress raw deflate (ZIP-style, negative window bits).
uint8_t* igir_zlib_inflater_decompress(
    igir_zlib_inflater* inflater,
    const uint8_t* input,
    size_t input_len,
    size_t* out_len,
    const char** error_msg);

void igir_zlib_inflater_dispose(igir_zlib_inflater* inflater);

/// CRC32 update (zlib crc32 compatible).
uint32_t igir_zlib_crc32(const uint8_t* data, size_t len, uint32_t crc);

void igir_zlib_free(void* ptr);

#ifdef __cplusplus
}
#endif

#endif
