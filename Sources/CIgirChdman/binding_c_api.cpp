// C ABI bridge for CHDman. Full implementation in binding_impl.cpp when MAME submodule is present.

#include "igir_chdman.h"

#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>

namespace {

char* dup_string(const std::string& s) {
    char* out = static_cast<char*>(malloc(s.size() + 1));
    if (out) {
        memcpy(out, s.c_str(), s.size() + 1);
    }
    return out;
}

void set_error(char** error_out, const std::string& msg) {
    if (error_out) {
        *error_out = dup_string(msg);
    }
}

}  // namespace

struct igir_chd_info {
    std::string inputFile;
    std::string type;
    uint32_t fileVersion = 0;
    uint64_t logicalSize = 0;
    uint32_t hunkSize = 0;
    uint32_t totalHunks = 0;
    uint32_t unitSize = 0;
    uint64_t totalUnits = 0;
    std::string compression[4];
    size_t compressionCount = 0;
    uint64_t chdSize = 0;
    std::string sha1;
    std::string dataSha1;
    bool hasSha1 = false;
    bool hasDataSha1 = false;
};

struct igir_chd_track_listing {
    std::string tocText;
    struct Track { int index; std::string filename; std::string type; uint64_t size; };
    std::vector<Track> tracks;
};

struct igir_chd_reader {
    void* nativeReader = nullptr;
    void (*destroyFn)(void*) = nullptr;
    int64_t (*readFn)(void*, uint8_t*, size_t, char**) = nullptr;
};

// Implemented in binding_impl.cpp when MAME deps are available.
igir_chd_info* igir_chdman_info_impl(const char* input_filename, char** error_out);
igir_chd_track_listing* igir_chdman_list_tracks_impl(
    const char* input_filename, int mode, const char* bin_pattern_or_base,
    const char* toc_name, char** error_out);
igir_chd_reader* igir_chdman_open_track_reader_impl(
    const char* input_filename, int mode, int track_index, char** error_out);
igir_chd_reader* igir_chdman_open_raw_reader_impl(const char* input_filename, char** error_out);

#if IGIR_HAS_MAME_CHDMAN

igir_chd_info* igir_chdman_info(const char* input_filename, char** error_out) {
    return igir_chdman_info_impl(input_filename, error_out);
}

igir_chd_track_listing* igir_chdman_list_tracks(
    const char* input_filename, int mode, const char* bin_pattern_or_base,
    const char* toc_name, char** error_out) {
    return igir_chdman_list_tracks_impl(input_filename, mode, bin_pattern_or_base, toc_name, error_out);
}

igir_chd_reader* igir_chdman_open_track_reader(
    const char* input_filename, int mode, int track_index, char** error_out) {
    return igir_chdman_open_track_reader_impl(input_filename, mode, track_index, error_out);
}

igir_chd_reader* igir_chdman_open_raw_reader(const char* input_filename, char** error_out) {
    return igir_chdman_open_raw_reader_impl(input_filename, error_out);
}

#else

igir_chd_info* igir_chdman_info(const char* input_filename, char** error_out) {
    (void)input_filename;
    set_error(error_out, "CHDman backend unavailable: initialize packages/chdman/deps/mame submodule");
    return nullptr;
}

igir_chd_track_listing* igir_chdman_list_tracks(
    const char* input_filename, int mode, const char* bin_pattern_or_base,
    const char* toc_name, char** error_out) {
    (void)input_filename; (void)mode; (void)bin_pattern_or_base; (void)toc_name;
    set_error(error_out, "CHDman backend unavailable: initialize packages/chdman/deps/mame submodule");
    return nullptr;
}

igir_chd_reader* igir_chdman_open_track_reader(
    const char* input_filename, int mode, int track_index, char** error_out) {
    (void)input_filename; (void)mode; (void)track_index;
    set_error(error_out, "CHDman backend unavailable: initialize packages/chdman/deps/mame submodule");
    return nullptr;
}

igir_chd_reader* igir_chdman_open_raw_reader(const char* input_filename, char** error_out) {
    (void)input_filename;
    set_error(error_out, "CHDman backend unavailable: initialize packages/chdman/deps/mame submodule");
    return nullptr;
}

#endif

void igir_chd_info_destroy(igir_chd_info* info) { delete info; }

const char* igir_chd_info_input_file(const igir_chd_info* info) {
    return info ? info->inputFile.c_str() : "";
}
const char* igir_chd_info_type(const igir_chd_info* info) {
    return info ? info->type.c_str() : "";
}
uint32_t igir_chd_info_file_version(const igir_chd_info* info) {
    return info ? info->fileVersion : 0;
}
uint64_t igir_chd_info_logical_size(const igir_chd_info* info) {
    return info ? info->logicalSize : 0;
}
uint32_t igir_chd_info_hunk_size(const igir_chd_info* info) {
    return info ? info->hunkSize : 0;
}
uint32_t igir_chd_info_total_hunks(const igir_chd_info* info) {
    return info ? info->totalHunks : 0;
}
uint32_t igir_chd_info_unit_size(const igir_chd_info* info) {
    return info ? info->unitSize : 0;
}
uint64_t igir_chd_info_total_units(const igir_chd_info* info) {
    return info ? info->totalUnits : 0;
}
size_t igir_chd_info_compression_count(const igir_chd_info* info) {
    return info ? info->compressionCount : 0;
}
const char* igir_chd_info_compression_at(const igir_chd_info* info, size_t index) {
    if (!info || index >= info->compressionCount) return "";
    return info->compression[index].c_str();
}
uint64_t igir_chd_info_chd_size(const igir_chd_info* info) {
    return info ? info->chdSize : 0;
}
const char* igir_chd_info_sha1(const igir_chd_info* info) {
    return info && info->hasSha1 ? info->sha1.c_str() : nullptr;
}
const char* igir_chd_info_data_sha1(const igir_chd_info* info) {
    return info && info->hasDataSha1 ? info->dataSha1.c_str() : nullptr;
}

void igir_chd_track_listing_destroy(igir_chd_track_listing* listing) { delete listing; }

const char* igir_chd_track_listing_toc_text(const igir_chd_track_listing* listing) {
    return listing ? listing->tocText.c_str() : "";
}
size_t igir_chd_track_listing_track_count(const igir_chd_track_listing* listing) {
    return listing ? listing->tracks.size() : 0;
}
int igir_chd_track_listing_track_index(const igir_chd_track_listing* listing, size_t index) {
    return listing && index < listing->tracks.size() ? listing->tracks[index].index : 0;
}
const char* igir_chd_track_listing_track_filename(const igir_chd_track_listing* listing, size_t index) {
    return listing && index < listing->tracks.size() ? listing->tracks[index].filename.c_str() : "";
}
const char* igir_chd_track_listing_track_type(const igir_chd_track_listing* listing, size_t index) {
    return listing && index < listing->tracks.size() ? listing->tracks[index].type.c_str() : "";
}
uint64_t igir_chd_track_listing_track_size(const igir_chd_track_listing* listing, size_t index) {
    return listing && index < listing->tracks.size() ? listing->tracks[index].size : 0;
}

int64_t igir_chd_reader_read(igir_chd_reader* reader, uint8_t* buffer, size_t max_bytes, char** error_out) {
    if (!reader || !reader->readFn) {
        set_error(error_out, "invalid CHD reader");
        return -1;
    }
    return reader->readFn(reader->nativeReader, buffer, max_bytes, error_out);
}

void igir_chd_reader_close(igir_chd_reader* reader) {
    if (!reader) return;
    if (reader->destroyFn && reader->nativeReader) {
        reader->destroyFn(reader->nativeReader);
    }
    delete reader;
}

void igir_chdman_free_string(char* str) { free(str); }
