#ifndef NIKON_PILL_CORE_H
#define NIKON_PILL_CORE_H

#include <stdbool.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/**
 * Callback invoked for each streamed log line from a running task.
 * `level`: 0 = info, 1 = ok, 2 = warn, 3 = error
 * `message`: UTF-8 null-terminated string (valid only for the duration of the callback).
 * `user_data`: opaque pointer passed into the API call.
 */
typedef void (*NpLogCallback)(int32_t level, const char *message, void *user_data);

/**
 * Free a heap-allocated UTF-8 string returned by any `np_*` function.
 * Safe to call with NULL.
 */
void np_free_string(char *ptr);

/**
 * Return the library version string (e.g. "0.4.0"). Caller must free with `np_free_string`.
 */
char *np_version(void);

/**
 * Compute the lowercase hex SHA-256 digest of a file on disk.
 * Returns a JSON object: `{"ok":true,"sha256":"...","bytes":123}` or `{"ok":false,"error":"..."}`.
 * Caller must free with `np_free_string`.
 */
char *np_sha256_file(const char *path);

/**
 * Detect and inspect a toolkit directory (either "nfp" or "fenestra").
 * - `kind`: "nfp" or "fenestra"
 * - `root_dir`: optional explicit toolkit root directory (NULL or "" to auto-discover under `resources_dir`)
 * - `resources_dir`: optional app bundle resources directory containing bundled `nfp/` and `fenestra/`
 * Returns a JSON object describing ToolkitInfo:
 *   `{"ok":true,"kind":"nfp","root":"...","features":[...],"mode":"bundled","ready":true,"patch_file":null,"notes":[...],"expected_input_sha":"...","expected_result_sha":"..."}`
 * Caller must free with `np_free_string`.
 */
char *np_detect_toolkit(const char *kind, const char *root_dir, const char *resources_dir);

/**
 * Validate NFP version ("NN.NN") and tag ("[a-z][0-9]"), and compute output filename preview.
 * Returns JSON: `{"version_ok":true,"tag_ok":true,"output_filename":"Z_8_0406.bin"}`.
 * Caller must free with `np_free_string`.
 */
char *np_validate_identity(const char *version, const char *tag);

/**
 * Request cancellation of the currently running check/build/verify task (thread-safe).
 */
void np_cancel_current_task(void);

/**
 * Run firmware compatibility & integrity check synchronously (call from a background thread).
 * - `request_json`: JSON object:
 *   {
 *     "kind": "nfp" | "fenestra",
 *     "toolkit_root": "/path/to/toolkit",
 *     "python_bin": "/path/to/python" (optional; auto-resolved if omitted/empty),
 *     "firmware_path": "/path/to/Z_8_0311.bin"
 *   }
 * Returns JSON:
 *   `{"ok":true,"compatible":true,"status":"COMPATIBLE","identity":"03.11","actual_sha256":"...","expected_sha256":"...","error":""}`
 * Caller must free with `np_free_string`.
 */
char *np_check_firmware(const char *request_json, NpLogCallback log_cb, void *user_data);

/**
 * Run firmware build synchronously (call from a background thread).
 * - `request_json`: JSON object:
 *   {
 *     "kind": "nfp" | "fenestra",
 *     "toolkit_root": "/path/to/toolkit",
 *     "python_bin": "/path/to/python" (optional),
 *     "firmware_path": "/path/to/Z_8_0311.bin",
 *     "features": ["video-recording", ...],
 *     "version": "04.08",
 *     "tag": "p0",
 *     "output_base_dir": "/path/to/output",
 *     "patch_file": "/path/to/cold-retry3.fxpatch" (optional for fenestra)
 *   }
 * Returns JSON:
 *   `{"ok":true,"cancelled":false,"output_dir":"...","output_bin":"...","output_sha256":"...","output_identity":"...","verify_status":"PASS|BASELINE_MATCH|NON_BASELINE|FAILED|PENDING","error":""}`
 * Caller must free with `np_free_string`.
 */
char *np_build_firmware(const char *request_json, NpLogCallback log_cb, void *user_data);

/**
 * Run independent verification of an already-built firmware image synchronously (call from a background thread).
 * - `request_json`: JSON object:
 *   {
 *     "kind": "nfp" | "fenestra",
 *     "toolkit_root": "/path/to/toolkit",
 *     "python_bin": "/path/to/python" (optional),
 *     "firmware_path": "/path/to/Z_8_0311.bin",
 *     "output_bin": "/path/to/Z_8_0408.bin",
 *     "features": ["video-recording", ...],
 *     "version": "04.08",
 *     "tag": "p0"
 *   }
 * Returns JSON:
 *   `{"ok":true,"passed":true,"status":"PASS","output_identity":"...","output_sha256":"...","error":""}`
 * Caller must free with `np_free_string`.
 */
char *np_verify_firmware(const char *request_json, NpLogCallback log_cb, void *user_data);

#ifdef __cplusplus
}
#endif

#endif /* NIKON_PILL_CORE_H */
