#pragma once

#include <stddef.h>
#include <stdint.h>

#if defined(__GNUC__) || defined(__clang__)
#define ORVEX_LT_API __attribute__((visibility("default")))
#else
#define ORVEX_LT_API
#endif

#ifdef __cplusplus
extern "C" {
#endif

typedef struct OrvexLTSession OrvexLTSession;

ORVEX_LT_API OrvexLTSession *orvex_lt_session_create(const char *listen_interfaces,
                                                     int download_rate_limit_bps,
                                                     int upload_rate_limit_bps);
ORVEX_LT_API void orvex_lt_session_destroy(OrvexLTSession *session);
ORVEX_LT_API void orvex_lt_session_set_rate_limits(OrvexLTSession *session,
                                                   int download_rate_limit_bps,
                                                   int upload_rate_limit_bps);
ORVEX_LT_API void orvex_lt_session_reopen_network_sockets(OrvexLTSession *session);
ORVEX_LT_API void orvex_lt_session_save_all_resume_data(OrvexLTSession *session);

ORVEX_LT_API int orvex_lt_add_magnet(OrvexLTSession *session,
                                     const char *task_id,
                                     const char *magnet_uri,
                                     const char *save_path,
                                     const uint8_t *resume_data,
                                     size_t resume_len,
                                     int sequential,
                                     int metadata_only_pause_payload,
                                     char *err_buf,
                                     size_t err_len);

ORVEX_LT_API int orvex_lt_add_torrent_file(OrvexLTSession *session,
                                           const char *task_id,
                                           const char *torrent_path,
                                           const char *save_path,
                                           const uint8_t *resume_data,
                                           size_t resume_len,
                                           int sequential,
                                           const uint8_t *file_priorities,
                                           size_t file_priority_count,
                                           char *err_buf,
                                           size_t err_len);

ORVEX_LT_API char *orvex_lt_parse_torrent_file_json(const char *torrent_path,
                                                    char *err_buf,
                                                    size_t err_len);

ORVEX_LT_API int orvex_lt_pause(OrvexLTSession *session, const char *task_id);
ORVEX_LT_API int orvex_lt_resume(OrvexLTSession *session, const char *task_id);
ORVEX_LT_API int orvex_lt_remove(OrvexLTSession *session, const char *task_id, int delete_files);
ORVEX_LT_API int orvex_lt_set_sequential(OrvexLTSession *session, const char *task_id, int enabled);
ORVEX_LT_API int orvex_lt_set_file_priorities(OrvexLTSession *session,
                                              const char *task_id,
                                              const uint8_t *priorities,
                                              size_t count);
ORVEX_LT_API int orvex_lt_save_resume_data(OrvexLTSession *session, const char *task_id);

ORVEX_LT_API char *orvex_lt_poll_snapshot_json(OrvexLTSession *session);
ORVEX_LT_API void orvex_lt_free_string(char *str);

#ifdef __cplusplus
}
#endif
