// Dolphin-backed implementation. Ported from packages/dolphin-tool/binding.cpp.

#if IGIR_HAS_DOLPHIN_TOOL

#include "igir_dolphin_tool.h"

#include <cstring>
#include <memory>
#include <string>

#include "DiscIO/Blob.h"

static std::string BlobFormatString(DiscIO::BlobType type) {
    switch (type) {
        case DiscIO::BlobType::GCZ: return "GCZ";
        case DiscIO::BlobType::WIA: return "WIA";
        case DiscIO::BlobType::RVZ: return "RVZ";
        default: return "UNKNOWN";
    }
}

struct DolphinReaderNative {
    std::unique_ptr<DiscIO::BlobReader> blob;
    uint64_t total = 0;
    uint64_t pos = 0;
};

static void destroy_dolphin_reader(void* ptr) {
    delete static_cast<DolphinReaderNative*>(ptr);
}

static int64_t read_dolphin_reader(void* ptr, uint8_t* buffer, size_t max_bytes, char** error_out) {
    auto* reader = static_cast<DolphinReaderNative*>(ptr);
    if (reader->pos >= reader->total) return 0;
    uint64_t n = std::min<uint64_t>(max_bytes, reader->total - reader->pos);
    if (!reader->blob->Read(reader->pos, n, buffer)) {
        if (error_out) *error_out = strdup("blob Read failed");
        return -1;
    }
    reader->pos += n;
    return static_cast<int64_t>(n);
}

igir_dolphin_info* igir_dolphin_tool_info_impl(const char* input_filename, char** error_out) {
    std::unique_ptr<DiscIO::BlobReader> blob = DiscIO::CreateBlobReader(input_filename);
    if (!blob) {
        if (error_out) {
            std::string msg = "failed to open blob: ";
            msg += input_filename;
            *error_out = strdup(msg.c_str());
        }
        return nullptr;
    }
    auto* info = new igir_dolphin_info();
    info->inputFile = input_filename;
    info->format = BlobFormatString(blob->GetBlobType());
    info->decompressedSize = blob->GetDataSize();
    return info;
}

igir_dolphin_reader* igir_dolphin_tool_open_reader_impl(const char* input_filename, char** error_out) {
    auto* native = new DolphinReaderNative();
    native->blob = DiscIO::CreateBlobReader(input_filename);
    if (!native->blob) {
        delete native;
        if (error_out) {
            std::string msg = "failed to open blob: ";
            msg += input_filename;
            *error_out = strdup(msg.c_str());
        }
        return nullptr;
    }
    native->total = native->blob->GetDataSize();
    auto* reader = new igir_dolphin_reader();
    reader->nativeReader = native;
    reader->destroyFn = destroy_dolphin_reader;
    reader->readFn = read_dolphin_reader;
    return reader;
}

#endif
