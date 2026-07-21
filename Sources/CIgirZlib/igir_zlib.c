#include "igir_zlib.h"

#include <stdlib.h>
#include <string.h>

#include <zlib.h>

struct igir_zlib_deflater {
    z_stream stream;
    int initialized;
    size_t chunk_size;
    uint8_t* chunk;
    uint8_t* output;
    size_t output_cap;
    size_t output_len;
};

const char* igir_zlib_version(void) {
    return zlibVersion();
}

static void append_output(igir_zlib_deflater* d, const uint8_t* data, size_t len) {
    if (len == 0) return;
    if (d->output_len + len > d->output_cap) {
        size_t new_cap = d->output_cap == 0 ? len * 2 : d->output_cap;
        while (new_cap < d->output_len + len) new_cap *= 2;
        uint8_t* new_buf = realloc(d->output, new_cap);
        if (!new_buf) return;
        d->output = new_buf;
        d->output_cap = new_cap;
    }
    memcpy(d->output + d->output_len, data, len);
    d->output_len += len;
}

igir_zlib_deflater* igir_zlib_deflater_create(int level) {
    igir_zlib_deflater* d = calloc(1, sizeof(*d));
    if (!d) return NULL;
    d->chunk_size = 16384;
    d->chunk = malloc(d->chunk_size);
    if (!d->chunk) {
        free(d);
        return NULL;
    }
    d->stream.zalloc = Z_NULL;
    d->stream.zfree = Z_NULL;
    d->stream.opaque = Z_NULL;
    if (deflateInit2(&d->stream, level, Z_DEFLATED, -MAX_WBITS, 8, Z_DEFAULT_STRATEGY) != Z_OK) {
        free(d->chunk);
        free(d);
        return NULL;
    }
    d->initialized = 1;
    return d;
}

void igir_zlib_deflater_destroy(igir_zlib_deflater* deflater) {
    if (!deflater) return;
    if (deflater->initialized) deflateEnd(&deflater->stream);
    free(deflater->chunk);
    free(deflater->output);
    free(deflater);
}

static uint8_t* finish_buffer(igir_zlib_deflater* d, size_t* out_len) {
    *out_len = d->output_len;
    uint8_t* result = d->output;
    d->output = NULL;
    d->output_cap = 0;
    d->output_len = 0;
    return result;
}

uint8_t* igir_zlib_deflater_compress(
    igir_zlib_deflater* deflater,
    const uint8_t* input,
    size_t input_len,
    int flush,
    size_t* out_len,
    const char** error_msg) {
    if (!deflater || !deflater->initialized) {
        if (error_msg) *error_msg = "deflater not initialized";
        return NULL;
    }
    deflater->output_len = 0;
    deflater->stream.next_in = (Bytef*)input;
    deflater->stream.avail_in = (uInt)input_len;

    int ret;
    do {
        deflater->stream.next_out = deflater->chunk;
        deflater->stream.avail_out = (uInt)deflater->chunk_size;
        ret = deflate(&deflater->stream, flush);
        if (ret != Z_OK && ret != Z_STREAM_END && ret != Z_BUF_ERROR) {
            if (error_msg) *error_msg = deflater->stream.msg ? deflater->stream.msg : "deflate failed";
            return NULL;
        }
        size_t have = deflater->chunk_size - deflater->stream.avail_out;
        append_output(deflater, deflater->chunk, have);
        if (ret == Z_STREAM_END || (ret == Z_BUF_ERROR && deflater->stream.avail_out > 0)) break;
    } while (deflater->stream.avail_in > 0 || deflater->stream.avail_out == 0);

    return finish_buffer(deflater, out_len);
}

uint8_t* igir_zlib_deflater_end(
    igir_zlib_deflater* deflater,
    size_t* out_len,
    const char** error_msg) {
    if (!deflater || !deflater->initialized) {
        *out_len = 0;
        return NULL;
    }
    deflater->output_len = 0;
    deflater->stream.next_in = Z_NULL;
    deflater->stream.avail_in = 0;

    int ret;
    do {
        deflater->stream.next_out = deflater->chunk;
        deflater->stream.avail_out = (uInt)deflater->chunk_size;
        ret = deflate(&deflater->stream, Z_FINISH);
        if (ret != Z_OK && ret != Z_STREAM_END) {
            if (error_msg) *error_msg = deflater->stream.msg ? deflater->stream.msg : "deflate end failed";
            deflateEnd(&deflater->stream);
            deflater->initialized = 0;
            return NULL;
        }
        size_t have = deflater->chunk_size - deflater->stream.avail_out;
        append_output(deflater, deflater->chunk, have);
    } while (ret != Z_STREAM_END);

    deflateEnd(&deflater->stream);
    deflater->initialized = 0;
    return finish_buffer(deflater, out_len);
}

void igir_zlib_deflater_dispose(igir_zlib_deflater* deflater) {
    if (!deflater) return;
    if (deflater->initialized) {
        deflateEnd(&deflater->stream);
        deflater->initialized = 0;
    }
}

struct igir_zlib_inflater {
    z_stream stream;
    int initialized;
    size_t chunk_size;
    uint8_t* chunk;
    uint8_t* output;
    size_t output_cap;
    size_t output_len;
};

igir_zlib_inflater* igir_zlib_inflater_create(void) {
    igir_zlib_inflater* inf = calloc(1, sizeof(*inf));
    if (!inf) return NULL;
    inf->chunk_size = 16384;
    inf->chunk = malloc(inf->chunk_size);
    if (!inf->chunk) {
        free(inf);
        return NULL;
    }
    inf->stream.zalloc = Z_NULL;
    inf->stream.zfree = Z_NULL;
    inf->stream.opaque = Z_NULL;
    if (inflateInit2(&inf->stream, -MAX_WBITS) != Z_OK) {
        free(inf->chunk);
        free(inf);
        return NULL;
    }
    inf->initialized = 1;
    return inf;
}

void igir_zlib_inflater_destroy(igir_zlib_inflater* inflater) {
    if (!inflater) return;
    if (inflater->initialized) inflateEnd(&inflater->stream);
    free(inflater->chunk);
    free(inflater->output);
    free(inflater);
}

static uint8_t* finish_inflate_buffer(igir_zlib_inflater* inf, size_t* out_len) {
    *out_len = inf->output_len;
    uint8_t* result = inf->output;
    inf->output = NULL;
    inf->output_cap = 0;
    inf->output_len = 0;
    return result;
}

static void append_inflate_output(igir_zlib_inflater* inf, const uint8_t* data, size_t len) {
    if (len == 0) return;
    if (inf->output_len + len > inf->output_cap) {
        size_t new_cap = inf->output_cap == 0 ? len * 2 : inf->output_cap;
        while (new_cap < inf->output_len + len) new_cap *= 2;
        uint8_t* new_buf = realloc(inf->output, new_cap);
        if (!new_buf) return;
        inf->output = new_buf;
        inf->output_cap = new_cap;
    }
    memcpy(inf->output + inf->output_len, data, len);
    inf->output_len += len;
}

uint8_t* igir_zlib_inflater_decompress(
    igir_zlib_inflater* inflater,
    const uint8_t* input,
    size_t input_len,
    size_t* out_len,
    const char** error_msg) {
    if (!inflater || !inflater->initialized) {
        if (error_msg) *error_msg = "inflater not initialized";
        return NULL;
    }
    inflater->output_len = 0;
    inflater->stream.next_in = (Bytef*)input;
    inflater->stream.avail_in = (uInt)input_len;

    int ret;
    do {
        inflater->stream.next_out = inflater->chunk;
        inflater->stream.avail_out = (uInt)inflater->chunk_size;
        ret = inflate(&inflater->stream, Z_FINISH);
        if (ret != Z_OK && ret != Z_STREAM_END && ret != Z_BUF_ERROR) {
            if (error_msg) *error_msg = inflater->stream.msg ? inflater->stream.msg : "inflate failed";
            return NULL;
        }
        size_t have = inflater->chunk_size - inflater->stream.avail_out;
        append_inflate_output(inflater, inflater->chunk, have);
        if (ret == Z_STREAM_END || (ret == Z_BUF_ERROR && inflater->stream.avail_out > 0)) break;
    } while (inflater->stream.avail_in > 0 || inflater->stream.avail_out == 0);

    return finish_inflate_buffer(inflater, out_len);
}

void igir_zlib_inflater_dispose(igir_zlib_inflater* inflater) {
    if (!inflater) return;
    if (inflater->initialized) {
        inflateEnd(&inflater->stream);
        inflater->initialized = 0;
    }
}

uint32_t igir_zlib_crc32(const uint8_t* data, size_t len, uint32_t crc) {
    return (uint32_t)crc32(crc, data, (uInt)len);
}

void igir_zlib_free(void* ptr) {
    free(ptr);
}
