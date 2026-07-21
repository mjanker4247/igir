#include "igir_zstd.h"

#include <stdlib.h>
#include <string.h>

#include <zstd.h>

struct igir_zstd_compressor {
    ZSTD_CCtx* cctx;
    int finalized;
};

struct igir_zstd_decompressor {
    ZSTD_DCtx* dctx;
    int finalized;
};

const char* igir_zstd_version(void) {
    return ZSTD_versionString();
}

igir_zstd_compressor* igir_zstd_compressor_create(int level, int threads) {
    igir_zstd_compressor* c = calloc(1, sizeof(*c));
    if (!c) return NULL;
    c->cctx = ZSTD_createCCtx();
    if (!c->cctx) {
        free(c);
        return NULL;
    }
    if (ZSTD_isError(ZSTD_CCtx_setParameter(c->cctx, ZSTD_c_compressionLevel, level))) {
        ZSTD_freeCCtx(c->cctx);
        free(c);
        return NULL;
    }
    // facebook/zstd SPM builds without ZSTD_MULTITHREAD; nbWorkers then errors.
    // Fall back to single-threaded compression so RVZSTD still works.
    if (threads > 1) {
        (void)ZSTD_CCtx_setParameter(c->cctx, ZSTD_c_nbWorkers, threads);
    }
    return c;
}

void igir_zstd_compressor_destroy(igir_zstd_compressor* compressor) {
    if (!compressor) return;
    if (compressor->cctx) ZSTD_freeCCtx(compressor->cctx);
    free(compressor);
}

static uint8_t* compress_stream(
    ZSTD_CCtx* cctx,
    const uint8_t* input,
    size_t input_len,
    ZSTD_EndDirective endOp,
    size_t* out_len,
    const char** error_msg,
    int free_ctx) {
    size_t out_cap = input_len > 0 ? ZSTD_compressBound(input_len) : ZSTD_CStreamOutSize();
    uint8_t* out = malloc(out_cap);
    if (!out) {
        if (error_msg) *error_msg = "out of memory";
        if (free_ctx) ZSTD_freeCCtx(cctx);
        return NULL;
    }

    ZSTD_inBuffer in = {input, input_len, 0};
    size_t total = 0;

    while (in.pos < in.size || endOp == ZSTD_e_end) {
        ZSTD_outBuffer ob = {out + total, out_cap - total, 0};
        size_t remaining = ZSTD_compressStream2(cctx, &ob, &in, endOp);
        if (ZSTD_isError(remaining)) {
            if (error_msg) *error_msg = ZSTD_getErrorName(remaining);
            free(out);
            if (free_ctx) ZSTD_freeCCtx(cctx);
            return NULL;
        }
        total += ob.pos;
        if (endOp == ZSTD_e_end && remaining == 0) break;
        if (endOp != ZSTD_e_end && in.pos >= in.size) break;
        if (total >= out_cap) {
            out_cap *= 2;
            uint8_t* bigger = realloc(out, out_cap);
            if (!bigger) {
                if (error_msg) *error_msg = "out of memory";
                free(out);
                if (free_ctx) ZSTD_freeCCtx(cctx);
                return NULL;
            }
            out = bigger;
        }
    }

    if (free_ctx) ZSTD_freeCCtx(cctx);
    *out_len = total;
    return out;
}

uint8_t* igir_zstd_compressor_compress(
    igir_zstd_compressor* compressor,
    const uint8_t* input,
    size_t input_len,
    size_t* out_len,
    const char** error_msg) {
    if (!compressor || !compressor->cctx || compressor->finalized) {
        if (error_msg) *error_msg = "compressor finalized";
        return NULL;
    }
    return compress_stream(compressor->cctx, input, input_len, ZSTD_e_continue, out_len, error_msg, 0);
}

uint8_t* igir_zstd_compressor_end(
    igir_zstd_compressor* compressor,
    size_t* out_len,
    const char** error_msg) {
    if (!compressor || compressor->finalized) {
        *out_len = 0;
        return NULL;
    }
    compressor->finalized = 1;
    ZSTD_CCtx* cctx = compressor->cctx;
    compressor->cctx = NULL;
    return compress_stream(cctx, NULL, 0, ZSTD_e_end, out_len, error_msg, 1);
}

uint8_t* igir_zstd_compress_non_threaded(
    const uint8_t* input,
    size_t input_len,
    int level,
    size_t* out_len,
    const char** error_msg) {
    size_t bound = ZSTD_compressBound(input_len);
    uint8_t* out = malloc(bound);
    if (!out) {
        if (error_msg) *error_msg = "out of memory";
        return NULL;
    }
    size_t compressed = ZSTD_compress(out, bound, input, input_len, level);
    if (ZSTD_isError(compressed)) {
        if (error_msg) *error_msg = ZSTD_getErrorName(compressed);
        free(out);
        return NULL;
    }
    *out_len = compressed;
    return out;
}

igir_zstd_decompressor* igir_zstd_decompressor_create(void) {
    igir_zstd_decompressor* d = calloc(1, sizeof(*d));
    if (!d) return NULL;
    d->dctx = ZSTD_createDCtx();
    if (!d->dctx) {
        free(d);
        return NULL;
    }
    return d;
}

void igir_zstd_decompressor_destroy(igir_zstd_decompressor* decompressor) {
    if (!decompressor) return;
    if (decompressor->dctx) ZSTD_freeDCtx(decompressor->dctx);
    free(decompressor);
}

static uint8_t* decompress_stream(
    ZSTD_DCtx* dctx,
    const uint8_t* input,
    size_t input_len,
    size_t* out_len,
    const char** error_msg,
    int free_ctx) {
    size_t out_cap = ZSTD_DStreamOutSize();
    uint8_t* out = malloc(out_cap);
    if (!out) {
        if (error_msg) *error_msg = "out of memory";
        if (free_ctx) ZSTD_freeDCtx(dctx);
        return NULL;
    }

    ZSTD_inBuffer in = {input, input_len, 0};
    size_t total = 0;

    while (in.pos < in.size) {
        ZSTD_outBuffer ob = {out + total, out_cap - total, 0};
        size_t ret = ZSTD_decompressStream(dctx, &ob, &in);
        if (ZSTD_isError(ret)) {
            if (error_msg) *error_msg = ZSTD_getErrorName(ret);
            free(out);
            if (free_ctx) ZSTD_freeDCtx(dctx);
            return NULL;
        }
        total += ob.pos;
        if (total >= out_cap) {
            out_cap *= 2;
            uint8_t* bigger = realloc(out, out_cap);
            if (!bigger) {
                if (error_msg) *error_msg = "out of memory";
                free(out);
                if (free_ctx) ZSTD_freeDCtx(dctx);
                return NULL;
            }
            out = bigger;
        }
    }

    if (free_ctx) ZSTD_freeDCtx(dctx);
    *out_len = total;
    return out;
}

uint8_t* igir_zstd_decompressor_decompress(
    igir_zstd_decompressor* decompressor,
    const uint8_t* input,
    size_t input_len,
    size_t* out_len,
    const char** error_msg) {
    if (!decompressor || !decompressor->dctx || decompressor->finalized) {
        if (error_msg) *error_msg = "decompressor finalized";
        return NULL;
    }
    return decompress_stream(decompressor->dctx, input, input_len, out_len, error_msg, 0);
}

uint8_t* igir_zstd_decompressor_end(
    igir_zstd_decompressor* decompressor,
    size_t* out_len,
    const char** error_msg) {
    if (!decompressor || decompressor->finalized) {
        *out_len = 0;
        return NULL;
    }
    decompressor->finalized = 1;
    ZSTD_DCtx* dctx = decompressor->dctx;
    decompressor->dctx = NULL;
    ZSTD_freeDCtx(dctx);
    *out_len = 0;
    return NULL;
}

void igir_zstd_free(void* ptr) {
    free(ptr);
}
