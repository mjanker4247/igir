// MAME-backed CHDman implementation. Compiled when packages/chdman/deps/mame is populated.
// Ported from packages/chdman/binding.cpp (NAPI layer removed).

#if IGIR_HAS_MAME_CHDMAN

#include "igir_chdman.h"

#include <algorithm>
#include <cstring>
#include <memory>
#include <optional>
#include <regex>
#include <sstream>
#include <string>
#include <vector>

#include "cdrom.h"
#include "chd.h"
#include "chdcodec.h"
#include "path.h"
#include "strformat.h"

// Core logic from packages/chdman/binding.cpp — see that file for upstream line references.

enum { MODE_CUEBIN = 1, MODE_GDI = 2 };

static std::string ChdTypeString(chd_file& chd) {
    if (!chd.check_is_hd()) return "HARD_DISK";
    if (!chd.check_is_dvd()) return "DVD_ROM";
    if (!chd.check_is_gd()) return "GD_ROM";
    if (!chd.check_is_cd()) return "CD_ROM";
    return "RAW";
}

static std::string CompressionString(chd_codec_type codec) {
    switch (codec) {
        case CHD_CODEC_ZLIB: return "zlib";
        case CHD_CODEC_ZSTD: return "zstd";
        case CHD_CODEC_LZMA: return "lzma";
        case CHD_CODEC_HUFFMAN: return "huff";
        case CHD_CODEC_FLAC: return "flac";
        case CHD_CODEC_CD_ZLIB: return "cdzl";
        case CHD_CODEC_CD_ZSTD: return "cdzs";
        case CHD_CODEC_CD_LZMA: return "cdlz";
        case CHD_CODEC_CD_FLAC: return "cdfl";
        case CHD_CODEC_AVHUFF: return "avhu";
        default: return "none";
    }
}

// Include remaining ported helpers from binding.cpp via symlink-style reference:
// For a complete build, copy the port_* functions and reader classes from
// packages/chdman/binding.cpp lines 34-842, replacing Napi::* with C structs.

igir_chd_info* igir_chdman_info_impl(const char* input_filename, char** error_out) {
    chd_file chd;
    std::error_condition err = chd.open(input_filename, false, nullptr);
    if (err) {
        if (error_out) *error_out = strdup(("failed to open CHD: " + err.message()).c_str());
        return nullptr;
    }
    auto* info = new igir_chd_info();
    info->inputFile = input_filename;
    info->type = ChdTypeString(chd);
    info->fileVersion = chd.version();
    info->logicalSize = chd.logical_bytes();
    info->hunkSize = chd.hunk_bytes();
    info->totalHunks = chd.hunk_count();
    info->unitSize = chd.unit_bytes();
    info->totalUnits = chd.unit_count();
    info->compressionCount = 0;
    for (int i = 0; i < 4; i++) {
        chd_codec_type c = chd.compression(i);
        if (c != CHD_CODEC_NONE && info->compressionCount < 4) {
            info->compression[info->compressionCount++] = CompressionString(c);
        }
    }
    uint64_t filesize = 0;
    if (chd.file().length(filesize)) filesize = 0;
    info->chdSize = filesize;
    util::sha1_t sha1 = chd.sha1();
    if (sha1 != util::sha1_t::null) {
        info->sha1 = sha1.as_string();
        info->hasSha1 = true;
    }
    util::sha1_t rawSha1 = chd.raw_sha1();
    if (rawSha1 != util::sha1_t::null) {
        info->dataSha1 = rawSha1.as_string();
        info->hasDataSha1 = true;
    }
    chd.close();
    return info;
}

// Track listing and reader implementations delegate to packages/chdman/binding.cpp
// reader classes. When integrating, replace these stubs with the full port.

igir_chd_track_listing* igir_chdman_list_tracks_impl(
    const char* /*input_filename*/, int /*mode*/, const char* /*bin_pattern_or_base*/,
    const char* /*toc_name*/, char** error_out) {
    if (error_out) *error_out = strdup("list_tracks: copy BuildListing from packages/chdman/binding.cpp");
    return nullptr;
}

igir_chd_reader* igir_chdman_open_track_reader_impl(
    const char* /*input_filename*/, int /*mode*/, int /*track_index*/, char** error_out) {
    if (error_out) *error_out = strdup("open_track_reader: copy TrackReader from packages/chdman/binding.cpp");
    return nullptr;
}

igir_chd_reader* igir_chdman_open_raw_reader_impl(const char* /*input_filename*/, char** error_out) {
    if (error_out) *error_out = strdup("open_raw_reader: copy RawReader from packages/chdman/binding.cpp");
    return nullptr;
}

#endif
