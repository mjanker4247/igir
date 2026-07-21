#ifndef IGIR_CHDMAN_H
#define IGIR_CHDMAN_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct igir_chd_info igir_chd_info;
typedef struct igir_chd_track_listing igir_chd_track_listing;
typedef struct igir_chd_reader igir_chd_reader;

enum {
    IGIR_CHDMAN_MODE_CUEBIN = 1,
    IGIR_CHDMAN_MODE_GDI = 2,
};

/// Query CHD header information. Caller frees with igir_chd_info_destroy.
igir_chd_info* igir_chdman_info(const char* input_filename, char** error_out);

void igir_chd_info_destroy(igir_chd_info* info);

const char* igir_chd_info_input_file(const igir_chd_info* info);
const char* igir_chd_info_type(const igir_chd_info* info);
uint32_t igir_chd_info_file_version(const igir_chd_info* info);
uint64_t igir_chd_info_logical_size(const igir_chd_info* info);
uint32_t igir_chd_info_hunk_size(const igir_chd_info* info);
uint32_t igir_chd_info_total_hunks(const igir_chd_info* info);
uint32_t igir_chd_info_unit_size(const igir_chd_info* info);
uint64_t igir_chd_info_total_units(const igir_chd_info* info);
size_t igir_chd_info_compression_count(const igir_chd_info* info);
const char* igir_chd_info_compression_at(const igir_chd_info* info, size_t index);
uint64_t igir_chd_info_chd_size(const igir_chd_info* info);
const char* igir_chd_info_sha1(const igir_chd_info* info);
const char* igir_chd_info_data_sha1(const igir_chd_info* info);

/// List tracks for cue/bin or gdi extraction.
igir_chd_track_listing* igir_chdman_list_tracks(
    const char* input_filename,
    int mode,
    const char* bin_pattern_or_base,
    const char* toc_name,
    char** error_out);

void igir_chd_track_listing_destroy(igir_chd_track_listing* listing);

const char* igir_chd_track_listing_toc_text(const igir_chd_track_listing* listing);
size_t igir_chd_track_listing_track_count(const igir_chd_track_listing* listing);
int igir_chd_track_listing_track_index(const igir_chd_track_listing* listing, size_t index);
const char* igir_chd_track_listing_track_filename(const igir_chd_track_listing* listing, size_t index);
const char* igir_chd_track_listing_track_type(const igir_chd_track_listing* listing, size_t index);
uint64_t igir_chd_track_listing_track_size(const igir_chd_track_listing* listing, size_t index);

/// Open a pull-based reader over a track or raw logical range.
igir_chd_reader* igir_chdman_open_track_reader(
    const char* input_filename,
    int mode,
    int track_index,
    char** error_out);

igir_chd_reader* igir_chdman_open_raw_reader(
    const char* input_filename,
    char** error_out);

/// Read up to max_bytes. Returns bytes read, 0 on EOF, -1 on error.
int64_t igir_chd_reader_read(igir_chd_reader* reader, uint8_t* buffer, size_t max_bytes, char** error_out);

void igir_chd_reader_close(igir_chd_reader* reader);

void igir_chdman_free_string(char* str);

#ifdef __cplusplus
}
#endif

#endif
