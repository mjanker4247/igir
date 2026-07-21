#ifndef IGIR_DOLPHIN_TOOL_H
#define IGIR_DOLPHIN_TOOL_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct igir_dolphin_info igir_dolphin_info;
typedef struct igir_dolphin_reader igir_dolphin_reader;

/// Query Dolphin container header information.
igir_dolphin_info* igir_dolphin_tool_info(const char* input_filename, char** error_out);

void igir_dolphin_info_destroy(igir_dolphin_info* info);

const char* igir_dolphin_info_input_file(const igir_dolphin_info* info);
const char* igir_dolphin_info_format(const igir_dolphin_info* info);
uint64_t igir_dolphin_info_decompressed_size(const igir_dolphin_info* info);

igir_dolphin_reader* igir_dolphin_tool_open_reader(
    const char* input_filename,
    char** error_out);

int64_t igir_dolphin_reader_read(
    igir_dolphin_reader* reader,
    uint8_t* buffer,
    size_t max_bytes,
    char** error_out);

void igir_dolphin_reader_close(igir_dolphin_reader* reader);

void igir_dolphin_tool_free_string(char* str);

#ifdef __cplusplus
}
#endif

#endif
