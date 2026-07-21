// C ABI bridge for Dolphin Tool. Full implementation in binding_impl.cpp when Dolphin submodule is present.

#include "igir_dolphin_tool.h"

#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>

struct igir_dolphin_info {
    std::string inputFile;
    std::string format;
    uint64_t decompressedSize = 0;
};

struct igir_dolphin_reader {
    void* nativeReader = nullptr;
    void (*destroyFn)(void*) = nullptr;
    int64_t (*readFn)(void*, uint8_t*, size_t, char**) = nullptr;
};

#if IGIR_HAS_DOLPHIN_TOOL

igir_dolphin_info* igir_dolphin_tool_info_impl(const char* input_filename, char** error_out);
igir_dolphin_reader* igir_dolphin_tool_open_reader_impl(const char* input_filename, char** error_out);

igir_dolphin_info* igir_dolphin_tool_info(const char* input_filename, char** error_out) {
    return igir_dolphin_tool_info_impl(input_filename, error_out);
}

igir_dolphin_reader* igir_dolphin_tool_open_reader(const char* input_filename, char** error_out) {
    return igir_dolphin_tool_open_reader_impl(input_filename, error_out);
}

#else

static void set_error(char** error_out, const char* msg) {
    if (error_out) {
        size_t len = strlen(msg);
        char* out = static_cast<char*>(malloc(len + 1));
        if (out) memcpy(out, msg, len + 1);
        *error_out = out;
    }
}

igir_dolphin_info* igir_dolphin_tool_info(const char* input_filename, char** error_out) {
    (void)input_filename;
    set_error(error_out, "Dolphin Tool backend unavailable: initialize packages/dolphin-tool/deps/dolphin submodule");
    return nullptr;
}

igir_dolphin_reader* igir_dolphin_tool_open_reader(const char* input_filename, char** error_out) {
    (void)input_filename;
    set_error(error_out, "Dolphin Tool backend unavailable: initialize packages/dolphin-tool/deps/dolphin submodule");
    return nullptr;
}

#endif

void igir_dolphin_info_destroy(igir_dolphin_info* info) { delete info; }

const char* igir_dolphin_info_input_file(const igir_dolphin_info* info) {
    return info ? info->inputFile.c_str() : "";
}
const char* igir_dolphin_info_format(const igir_dolphin_info* info) {
    return info ? info->format.c_str() : "";
}
uint64_t igir_dolphin_info_decompressed_size(const igir_dolphin_info* info) {
    return info ? info->decompressedSize : 0;
}

int64_t igir_dolphin_reader_read(
    igir_dolphin_reader* reader, uint8_t* buffer, size_t max_bytes, char** error_out) {
    if (!reader || !reader->readFn) {
        if (error_out) {
            char* msg = static_cast<char*>(malloc(1));
            if (msg) msg[0] = '\0';
            *error_out = msg;
        }
        return -1;
    }
    return reader->readFn(reader->nativeReader, buffer, max_bytes, error_out);
}

void igir_dolphin_reader_close(igir_dolphin_reader* reader) {
    if (!reader) return;
    if (reader->destroyFn && reader->nativeReader) {
        reader->destroyFn(reader->nativeReader);
    }
    delete reader;
}

void igir_dolphin_tool_free_string(char* str) { free(str); }
