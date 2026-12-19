/*
 * mojing_ffi.h - C ABI of the Mojing static-resource hot-update library.
 *
 * Every mj_* function (except mj_version / mj_free_string) returns an int32 error
 * code (0 = OK) and writes a heap JSON string to *out_json (pass NULL to ignore).
 * The JSON string MUST be released with mj_free_string().
 *   success: function specific JSON document
 *   failure: {"code":N,"name":"HASH_MISMATCH","message":"..."}
 * Functions never unwind/crash across the boundary (panics => MJ_PANIC).
 * All calls are blocking; call them off the UI thread.
 */
#ifndef MOJING_FFI_H
#define MOJING_FFI_H

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

enum {
  MJ_OK = 0,
  MJ_INVALID_ARGUMENT = 1,
  MJ_IO = 2,
  MJ_NOT_FOUND = 3,
  MJ_HASH_MISMATCH = 4,
  MJ_ZIP_CORRUPT = 5,
  MJ_PATH_TRAVERSAL = 6,
  MJ_SIZE_LIMIT = 7,
  MJ_PATCH_FAILED = 8,
  MJ_DISK_SPACE = 9,
  MJ_SWITCH_FAILED = 10, /* critical: previous state NOT restored */
  MJ_ROLLED_BACK = 11,   /* switch failed, previous state restored */
  MJ_PANIC = 12,
  MJ_INDEX_INVALID = 13,
  MJ_ALREADY_EXISTS = 14
};

const char *mj_version(void);
void mj_free_string(char *s);

int32_t mj_sha256_file(const char *path, char **out_json);
int32_t mj_sha256_text(const char *text, char **out_json);
int32_t mj_verify_file(const char *path, const char *expected_sha256, uint64_t expected_size, char **out_json);
int32_t mj_unzip(const char *zip_path, const char *dest_dir, uint64_t max_total_bytes,
                 uint64_t max_entry_bytes, uint32_t max_entries, char **out_json);
int32_t mj_bspatch_file(const char *old_path, const char *patch_path, const char *new_path,
                        const char *expected_sha256, char **out_json);
int32_t mj_apply_diff(const char *base_dir, const char *diff_zip, const char *out_dir, char **out_json);
int32_t mj_disk_available(const char *path, char **out_json);
int32_t mj_check_disk_space(const char *path, uint64_t required_bytes, char **out_json);
int32_t mj_verify_dir(const char *dir, char **out_json);

int32_t mj_stage_full(const char *root, const char *zip_path, uint64_t max_total_bytes, char **out_json);
int32_t mj_stage_diff(const char *root, const char *diff_zip, uint64_t max_total_bytes, char **out_json);
int32_t mj_commit_switch(const char *root, uint32_t max_backups, char **out_json);
int32_t mj_rollback(const char *root, char **out_json);
int32_t mj_recover(const char *root, char **out_json);
int32_t mj_reset_to_builtin(const char *root, char **out_json);
int32_t mj_active_info(const char *root, char **out_json);
int32_t mj_clean(const char *root, uint32_t keep_backups, const char *tmp_dir,
                 uint64_t tmp_max_age_secs, char **out_json);

#ifdef __cplusplus
}
#endif

#endif /* MOJING_FFI_H */
