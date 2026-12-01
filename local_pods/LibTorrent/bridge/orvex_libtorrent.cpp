#include "orvex_libtorrent.h"

#include <algorithm>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <iomanip>
#include <map>
#include <memory>
#include <mutex>
#include <sstream>
#include <string>
#include <unordered_map>
#include <vector>

#include <libtorrent/add_torrent_params.hpp>
#include <libtorrent/alert_types.hpp>
#include <libtorrent/bencode.hpp>
#include <libtorrent/create_torrent.hpp>
#include <libtorrent/download_priority.hpp>
#include <libtorrent/error_code.hpp>
#include <libtorrent/hex.hpp>
#include <libtorrent/magnet_uri.hpp>
#include <libtorrent/read_resume_data.hpp>
#include <libtorrent/session.hpp>
#include <libtorrent/settings_pack.hpp>
#include <libtorrent/torrent_handle.hpp>
#include <libtorrent/torrent_info.hpp>
#include <libtorrent/torrent_status.hpp>
#include <libtorrent/write_resume_data.hpp>

struct OrvexLTSession {
  std::unique_ptr<lt::session> session;
  std::mutex mutex;
  std::unordered_map<std::string, lt::torrent_handle> tasks;
  std::unordered_map<uint32_t, std::string> id_to_task;
  std::unordered_map<std::string, std::string> task_errors;
  std::unordered_map<std::string, bool> metadata_only_flags;
};

namespace {

void write_error(char *err_buf, size_t err_len, const std::string &msg) {
  if (!err_buf || err_len == 0) return;
  std::snprintf(err_buf, err_len, "%s", msg.c_str());
}

std::string json_escape(const std::string &in) {
  std::ostringstream oss;
  for (unsigned char c : in) {
    switch (c) {
      case '"': oss << "\\\""; break;
      case '\\': oss << "\\\\"; break;
      case '\b': oss << "\\b"; break;
      case '\f': oss << "\\f"; break;
      case '\n': oss << "\\n"; break;
      case '\r': oss << "\\r"; break;
      case '\t': oss << "\\t"; break;
      default:
        if (c < 0x20) {
          oss << "\\u" << std::hex << std::setw(4) << std::setfill('0') << static_cast<int>(c) << std::dec;
        } else {
          oss << static_cast<char>(c);
        }
        break;
    }
  }
  return oss.str();
}

std::string base64_encode(const std::vector<char> &buf) {
  static constexpr char kTable[] = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
  std::string out;
  out.reserve(((buf.size() + 2) / 3) * 4);
  uint32_t val = 0;
  int valb = -6;
  for (unsigned char c : buf) {
    val = (val << 8) + c;
    valb += 8;
    while (valb >= 0) {
      out.push_back(kTable[(val >> valb) & 0x3F]);
      valb -= 6;
    }
  }
  if (valb > -6) out.push_back(kTable[((val << 8) >> (valb + 8)) & 0x3F]);
  while (out.size() % 4) out.push_back('=');
  return out;
}

std::string info_hash_hex(const lt::info_hash_t &ih) {
  std::ostringstream oss;
  oss << ih.get_best();
  return oss.str();
}

const char *state_string(const lt::torrent_status &st) {
  if (st.errc) return "error";
  if ((st.flags & lt::torrent_flags::paused) != lt::torrent_flags_t{}) {
    if (st.is_seeding || st.is_finished) return "completed";
    return "paused";
  }
  if (st.is_seeding || st.is_finished) return "completed";
  switch (st.state) {
    case lt::torrent_status::checking_files:
    case lt::torrent_status::checking_resume_data:
      return "queued";
    case lt::torrent_status::downloading_metadata:
      return "metadata";
    case lt::torrent_status::downloading:
    case lt::torrent_status::finished:
    case lt::torrent_status::seeding:
      return st.is_finished ? "completed" : "downloading";
    default:
      return "queued";
  }
}

char *dup_c_string(const std::string &s) {
  char *out = static_cast<char *>(std::malloc(s.size() + 1));
  if (!out) return nullptr;
  std::memcpy(out, s.data(), s.size());
  out[s.size()] = '\0';
  return out;
}

std::vector<lt::download_priority_t> normalize_priorities(const uint8_t *raw, size_t count) {
  std::vector<lt::download_priority_t> out;
  out.reserve(count);
  for (size_t i = 0; i < count; ++i) {
    uint8_t v = raw[i];
    if (v == 0) out.push_back(lt::dont_download);
    else if (v >= 7) out.push_back(lt::top_priority);
    else out.push_back(lt::default_priority);
  }
  return out;
}

int register_handle_locked(OrvexLTSession *s, const std::string &task_id, lt::add_torrent_params &params,
                           bool metadata_only, char *err_buf, size_t err_len) {
  lt::error_code ec;
  lt::torrent_handle h = s->session->add_torrent(std::move(params), ec);
  if (ec || !h.is_valid()) {
    write_error(err_buf, err_len, ec ? ec.message() : "无法添加种子任务");
    return -1;
  }
  s->tasks[task_id] = h;
  s->id_to_task[h.id()] = task_id;
  s->task_errors.erase(task_id);
  if (metadata_only) s->metadata_only_flags[task_id] = true;
  else s->metadata_only_flags.erase(task_id);
  return 0;
}

void append_fallback_trackers(lt::add_torrent_params &params) {
  static constexpr const char *kFallbackTrackers[] = {
      "udp://tracker.opentrackr.org:1337/announce",
      "https://tracker.moeblog.cn:443/announce",
      "https://tracker.tamersunion.org:443/announce",
      "udp://open.stealth.si:80/announce",
      "udp://tracker.torrent.eu.org:451/announce",
      "udp://exodus.desync.com:6969/announce",
      "http://t.nyaatracker.com:80/announce",
      "http://open.acgtracker.com:1096/announce",
      "udp://tracker.dler.org:6969/announce",
      "http://nyaa.tracker.wf:7777/announce",
      "https://tr.nyacat.pw:443/announce",
      "udp://opentracker.io:6969/announce",
  };
  int max_tier = 0;
  for (size_t i = 0; i < params.tracker_tiers.size(); ++i) {
    max_tier = std::max(max_tier, params.tracker_tiers[i] + 1);
  }
  for (const char *url : kFallbackTrackers) {
    if (std::find(params.trackers.begin(), params.trackers.end(), url) == params.trackers.end()) {
      params.trackers.emplace_back(url);
      if (!params.tracker_tiers.empty()) {
        params.tracker_tiers.push_back(max_tier);
      }
    }
  }
}

}  // namespace

extern "C" {

ORVEX_LT_API OrvexLTSession *orvex_lt_session_create(const char *listen_interfaces,
                                                     int download_rate_limit_bps,
                                                     int upload_rate_limit_bps) {
  lt::settings_pack pack;
  pack.set_str(lt::settings_pack::user_agent, "OrvexRN/1.0 libtorrent/2.0");
  pack.set_str(lt::settings_pack::listen_interfaces,
               (listen_interfaces && listen_interfaces[0] != '\0') ? listen_interfaces : "0.0.0.0:0,[::]:0");
  pack.set_str(lt::settings_pack::dht_bootstrap_nodes,
               "router.bittorrent.com:6881,router.utorrent.com:6881,dht.transmissionbt.com:6881,dht.libtorrent.org:25401");
  pack.set_bool(lt::settings_pack::enable_dht, true);
  pack.set_bool(lt::settings_pack::enable_lsd, true);
  pack.set_bool(lt::settings_pack::enable_upnp, true);
  pack.set_bool(lt::settings_pack::enable_natpmp, true);
  pack.set_bool(lt::settings_pack::announce_to_all_trackers, true);
  pack.set_bool(lt::settings_pack::announce_to_all_tiers, true);
  pack.set_int(lt::settings_pack::mixed_mode_algorithm, lt::settings_pack::prefer_tcp);
  pack.set_bool(lt::settings_pack::enable_incoming_tcp, true);
  pack.set_bool(lt::settings_pack::enable_outgoing_tcp, true);
  pack.set_bool(lt::settings_pack::enable_incoming_utp, true);
  pack.set_bool(lt::settings_pack::enable_outgoing_utp, true);
  pack.set_bool(lt::settings_pack::allow_multiple_connections_per_ip, true);
  pack.set_int(lt::settings_pack::connections_limit, 240);
  pack.set_int(lt::settings_pack::connection_speed, 80);
  pack.set_int(lt::settings_pack::active_downloads, 6);
  pack.set_int(lt::settings_pack::active_seeds, 4);
  pack.set_int(lt::settings_pack::active_limit, 16);
  pack.set_int(lt::settings_pack::max_out_request_queue, 1500);
  pack.set_int(lt::settings_pack::max_allowed_in_request_queue, 2000);
  pack.set_int(lt::settings_pack::peer_connect_timeout, 10);
  pack.set_int(lt::settings_pack::request_timeout, 20);
  pack.set_int(lt::settings_pack::download_rate_limit, std::max(0, download_rate_limit_bps));
  pack.set_int(lt::settings_pack::upload_rate_limit, std::max(0, upload_rate_limit_bps));
  pack.set_int(lt::settings_pack::alert_mask,
               lt::alert_category::status | lt::alert_category::storage | lt::alert_category::error);

  auto *ctx = new OrvexLTSession();
  ctx->session = std::make_unique<lt::session>(pack);
  return ctx;
}

ORVEX_LT_API void orvex_lt_session_destroy(OrvexLTSession *session) {
  if (!session) return;
  {
    std::lock_guard<std::mutex> lock(session->mutex);
    session->tasks.clear();
    session->id_to_task.clear();
    session->session.reset();
  }
  delete session;
}

ORVEX_LT_API void orvex_lt_session_set_rate_limits(OrvexLTSession *session,
                                                   int download_rate_limit_bps,
                                                   int upload_rate_limit_bps) {
  if (!session) return;
  std::lock_guard<std::mutex> lock(session->mutex);
  if (!session->session) return;
  lt::settings_pack pack;
  pack.set_int(lt::settings_pack::download_rate_limit, std::max(0, download_rate_limit_bps));
  pack.set_int(lt::settings_pack::upload_rate_limit, std::max(0, upload_rate_limit_bps));
  session->session->apply_settings(pack);
}

ORVEX_LT_API void orvex_lt_session_reopen_network_sockets(OrvexLTSession *session) {
  if (!session) return;
  std::lock_guard<std::mutex> lock(session->mutex);
  if (!session->session) return;
  session->session->reopen_network_sockets(lt::session::reopen_map_ports);
}

ORVEX_LT_API void orvex_lt_session_save_all_resume_data(OrvexLTSession *session) {
  if (!session) return;
  std::lock_guard<std::mutex> lock(session->mutex);
  if (!session->session) return;
  for (auto &kv : session->tasks) {
    if (kv.second.is_valid()) {
      kv.second.save_resume_data(lt::torrent_handle::save_info_dict | lt::torrent_handle::flush_disk_cache);
    }
  }
}

ORVEX_LT_API int orvex_lt_add_magnet(OrvexLTSession *session,
                                     const char *task_id,
                                     const char *magnet_uri,
                                     const char *save_path,
                                     const uint8_t *resume_data,
                                     size_t resume_len,
                                     int sequential,
                                     int metadata_only_pause_payload,
                                     char *err_buf,
                                     size_t err_len) {
  if (!session || !task_id || !magnet_uri || !save_path) {
    write_error(err_buf, err_len, "磁力参数缺失");
    return -1;
  }
  std::lock_guard<std::mutex> lock(session->mutex);
  if (!session->session) {
    write_error(err_buf, err_len, "BT 会话未启动");
    return -1;
  }
  {
    auto existing = session->tasks.find(task_id);
    if (existing != session->tasks.end() && existing->second.is_valid()) {
      return 0;
    }
  }

  lt::add_torrent_params params;
  lt::error_code ec;
  bool loaded_resume = false;
  if (resume_data && resume_len > 0) {
    lt::span<char const> span(reinterpret_cast<const char *>(resume_data), static_cast<std::ptrdiff_t>(resume_len));
    params = lt::read_resume_data(span, ec);
    if (!ec) {
      loaded_resume = true;
    } else {
      params = lt::add_torrent_params{};
      ec.clear();
    }
  }
  if (!loaded_resume) {
    params = lt::parse_magnet_uri(magnet_uri, ec);
    if (ec) {
      write_error(err_buf, err_len, std::string("磁力链接格式无效: ") + ec.message());
      return -1;
    }
  }
  params.save_path = save_path;
  params.flags &= ~lt::torrent_flags::auto_managed;
  if (sequential) params.flags |= lt::torrent_flags::sequential_download;
  else params.flags &= ~lt::torrent_flags::sequential_download;
  if (metadata_only_pause_payload && !loaded_resume) {
    params.flags |= lt::torrent_flags::default_dont_download;
  }
  append_fallback_trackers(params);
  return register_handle_locked(session, task_id, params, metadata_only_pause_payload != 0 && !loaded_resume, err_buf, err_len);
}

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
                                           size_t err_len) {
  if (!session || !task_id || !torrent_path || !save_path) {
    write_error(err_buf, err_len, "种子参数缺失");
    return -1;
  }
  std::lock_guard<std::mutex> lock(session->mutex);
  if (!session->session) {
    write_error(err_buf, err_len, "BT 会话未启动");
    return -1;
  }
  {
    auto existing = session->tasks.find(task_id);
    if (existing != session->tasks.end() && existing->second.is_valid()) {
      return 0;
    }
  }

  lt::add_torrent_params params;
  lt::error_code ec;
  bool loaded_resume = false;
  if (resume_data && resume_len > 0) {
    lt::span<char const> span(reinterpret_cast<const char *>(resume_data), static_cast<std::ptrdiff_t>(resume_len));
    params = lt::read_resume_data(span, ec);
    if (!ec && params.ti) {
      loaded_resume = true;
    } else {
      params = lt::add_torrent_params{};
      ec.clear();
    }
  }
  if (!loaded_resume) {
    params.ti = std::make_shared<lt::torrent_info>(torrent_path, ec);
    if (ec || !params.ti) {
      write_error(err_buf, err_len, std::string("无法解析种子文件: ") + ec.message());
      return -1;
    }
  }
  params.save_path = save_path;
  params.flags &= ~lt::torrent_flags::auto_managed;
  if (sequential) params.flags |= lt::torrent_flags::sequential_download;
  else params.flags &= ~lt::torrent_flags::sequential_download;
  if (file_priorities && file_priority_count > 0) {
    params.file_priorities = normalize_priorities(file_priorities, file_priority_count);
  }
  append_fallback_trackers(params);
  return register_handle_locked(session, task_id, params, false, err_buf, err_len);
}

ORVEX_LT_API char *orvex_lt_parse_torrent_file_json(const char *torrent_path,
                                                    char *err_buf,
                                                    size_t err_len) {
  if (!torrent_path) {
    write_error(err_buf, err_len, "种子路径为空");
    return nullptr;
  }
  lt::error_code ec;
  lt::torrent_info ti(torrent_path, ec);
  if (ec) {
    write_error(err_buf, err_len, std::string("解析种子失败: ") + ec.message());
    return nullptr;
  }
  const auto &fs = ti.files();
  std::ostringstream oss;
  oss << "{\"name\":\"" << json_escape(ti.name()) << "\""
      << ",\"infoHash\":\"" << json_escape(info_hash_hex(ti.info_hashes())) << "\""
      << ",\"totalSize\":" << ti.total_size()
      << ",\"files\":[";
  for (int i = 0; i < fs.num_files(); ++i) {
    if (i > 0) oss << ",";
    lt::file_index_t idx{i};
    oss << "{\"index\":" << i
        << ",\"path\":\"" << json_escape(std::string(fs.file_path(idx))) << "\""
        << ",\"size\":" << fs.file_size(idx) << "}";
  }
  oss << "]}";
  return dup_c_string(oss.str());
}

ORVEX_LT_API int orvex_lt_pause(OrvexLTSession *session, const char *task_id) {
  if (!session || !task_id) return -1;
  std::lock_guard<std::mutex> lock(session->mutex);
  auto it = session->tasks.find(task_id);
  if (it == session->tasks.end() || !it->second.is_valid()) return -1;
  it->second.unset_flags(lt::torrent_flags::auto_managed);
  it->second.pause(lt::torrent_handle::graceful_pause);
  return 0;
}

ORVEX_LT_API int orvex_lt_resume(OrvexLTSession *session, const char *task_id) {
  if (!session || !task_id) return -1;
  std::lock_guard<std::mutex> lock(session->mutex);
  auto it = session->tasks.find(task_id);
  if (it == session->tasks.end() || !it->second.is_valid()) return -1;
  session->task_errors.erase(task_id);
  it->second.clear_error();
  it->second.unset_flags(lt::torrent_flags::auto_managed | lt::torrent_flags::paused);
  it->second.resume();
  return 0;
}

ORVEX_LT_API int orvex_lt_remove(OrvexLTSession *session, const char *task_id, int delete_files) {
  if (!session || !task_id) return -1;
  std::lock_guard<std::mutex> lock(session->mutex);
  auto it = session->tasks.find(task_id);
  if (it == session->tasks.end()) return 0;
  lt::torrent_handle h = it->second;
  if (h.is_valid()) {
    session->id_to_task.erase(h.id());
    if (session->session) {
      session->session->remove_torrent(h, delete_files ? lt::session::delete_files : lt::remove_flags_t{});
    }
  }
  session->tasks.erase(it);
  session->task_errors.erase(task_id);
  session->metadata_only_flags.erase(task_id);
  return 0;
}

ORVEX_LT_API int orvex_lt_set_sequential(OrvexLTSession *session, const char *task_id, int enabled) {
  if (!session || !task_id) return -1;
  std::lock_guard<std::mutex> lock(session->mutex);
  auto it = session->tasks.find(task_id);
  if (it == session->tasks.end() || !it->second.is_valid()) return -1;
  if (enabled) it->second.set_flags(lt::torrent_flags::sequential_download);
  else it->second.unset_flags(lt::torrent_flags::sequential_download);
  return 0;
}

ORVEX_LT_API int orvex_lt_set_file_priorities(OrvexLTSession *session,
                                              const char *task_id,
                                              const uint8_t *priorities,
                                              size_t count) {
  if (!session || !task_id || !priorities || count == 0) return -1;
  std::lock_guard<std::mutex> lock(session->mutex);
  auto it = session->tasks.find(task_id);
  if (it == session->tasks.end() || !it->second.is_valid()) return -1;
  std::vector<lt::download_priority_t> prios = normalize_priorities(priorities, count);
  it->second.prioritize_files(prios);
  session->metadata_only_flags.erase(task_id);
  // Ensure newly selected files (including Revive on completed tasks) immediately resume.
  it->second.unset_flags(lt::torrent_flags::paused | lt::torrent_flags::auto_managed);
  it->second.resume();
  return 0;
}

ORVEX_LT_API int orvex_lt_save_resume_data(OrvexLTSession *session, const char *task_id) {
  if (!session || !task_id) return -1;
  std::lock_guard<std::mutex> lock(session->mutex);
  auto it = session->tasks.find(task_id);
  if (it == session->tasks.end() || !it->second.is_valid()) return -1;
  it->second.save_resume_data(lt::torrent_handle::save_info_dict | lt::torrent_handle::flush_disk_cache);
  return 0;
}

ORVEX_LT_API char *orvex_lt_poll_snapshot_json(OrvexLTSession *session) {
  if (!session) return dup_c_string("{\"torrents\":[],\"resumeData\":{},\"finishedTaskIds\":[]}");
  std::lock_guard<std::mutex> lock(session->mutex);
  if (!session->session) return dup_c_string("{\"torrents\":[],\"resumeData\":{},\"finishedTaskIds\":[]}");

  std::unordered_map<std::string, std::string> resume_map;
  std::vector<std::string> finished_ids;

  std::vector<lt::alert *> alerts;
  session->session->pop_alerts(&alerts);
  for (lt::alert *a : alerts) {
    if (auto *rda = lt::alert_cast<lt::save_resume_data_alert>(a)) {
      auto id_it = session->id_to_task.find(rda->handle.id());
      if (id_it != session->id_to_task.end()) {
        std::vector<char> buf = lt::write_resume_data_buf(rda->params);
        resume_map[id_it->second] = base64_encode(buf);
      }
    } else if (auto *fa = lt::alert_cast<lt::torrent_finished_alert>(a)) {
      auto id_it = session->id_to_task.find(fa->handle.id());
      if (id_it != session->id_to_task.end()) {
        finished_ids.push_back(id_it->second);
      }
    } else if (auto *ma = lt::alert_cast<lt::metadata_received_alert>(a)) {
      auto id_it = session->id_to_task.find(ma->handle.id());
      if (id_it != session->id_to_task.end()) {
        if (session->metadata_only_flags[id_it->second]) {
          ma->handle.pause(lt::torrent_handle::graceful_pause);
        }
        ma->handle.save_resume_data(lt::torrent_handle::save_info_dict);
      }
    } else if (auto *ea = lt::alert_cast<lt::torrent_error_alert>(a)) {
      auto id_it = session->id_to_task.find(ea->handle.id());
      if (id_it != session->id_to_task.end()) {
        session->task_errors[id_it->second] = ea->error.message();
      }
    }
  }

  std::ostringstream oss;
  oss << "{\"torrents\":[";
  bool first_t = true;
  for (auto &kv : session->tasks) {
    const std::string &task_id = kv.first;
    lt::torrent_handle &h = kv.second;
    if (!h.is_valid()) continue;

    if (!first_t) oss << ",";
    first_t = false;

    lt::torrent_status st = h.status(lt::torrent_handle::query_name);
    auto ti = h.torrent_file();
    bool has_meta = (ti != nullptr) && st.has_metadata;
    bool sequential = (st.flags & lt::torrent_flags::sequential_download) != lt::torrent_flags_t{};
    std::string err_msg = st.errc ? st.errc.message() : session->task_errors[task_id];

    std::vector<std::int64_t> file_prog;
    std::vector<lt::download_priority_t> file_prios;
    if (has_meta) {
      h.file_progress(file_prog, lt::torrent_handle::piece_granularity);
      file_prios = h.get_file_priorities();
    }

    int64_t wanted_total = st.total_wanted;
    int64_t wanted_done = st.total_wanted_done;
    double progress = wanted_total > 0
        ? std::min(1.0, std::max(0.0, static_cast<double>(wanted_done) / static_cast<double>(wanted_total)))
        : static_cast<double>(st.progress);
    const char *state = state_string(st);
    if (session->metadata_only_flags[task_id] && has_meta &&
        (st.flags & lt::torrent_flags::paused) != lt::torrent_flags_t{}) {
      state = "paused";
    }

    oss << "{\"taskId\":\"" << json_escape(task_id) << "\""
        << ",\"title\":\"" << json_escape(ti ? ti->name() : st.name) << "\""
        << ",\"infoHash\":\"" << json_escape(info_hash_hex(st.info_hashes)) << "\""
        << ",\"state\":\"" << state << "\""
        << ",\"hasMetadata\":" << (has_meta ? "true" : "false")
        << ",\"sequential\":" << (sequential ? "true" : "false")
        << ",\"progress\":" << progress
        << ",\"totalBytes\":" << wanted_total
        << ",\"downloadedBytes\":" << wanted_done
        << ",\"downloadRateBps\":" << st.download_payload_rate
        << ",\"uploadRateBps\":" << st.upload_payload_rate
        << ",\"numPeers\":" << st.num_peers
        << ",\"numSeeds\":" << st.num_seeds
        << ",\"errorMessage\":\"" << json_escape(err_msg) << "\""
        << ",\"files\":[";

    if (has_meta) {
      const auto &fs = ti->files();
      for (int i = 0; i < fs.num_files(); ++i) {
        if (i > 0) oss << ",";
        lt::file_index_t idx{i};
        int64_t fsize = fs.file_size(idx);
        int64_t fdone = (i < static_cast<int>(file_prog.size())) ? file_prog[i] : 0;
        uint8_t fprio = (i < static_cast<int>(file_prios.size())) ? static_cast<uint8_t>(file_prios[i]) : 4;
        double fprogress = fsize > 0
            ? std::min(1.0, std::max(0.0, static_cast<double>(fdone) / static_cast<double>(fsize)))
            : 1.0;
        oss << "{\"index\":" << i
            << ",\"path\":\"" << json_escape(std::string(fs.file_path(idx))) << "\""
            << ",\"size\":" << fsize
            << ",\"progress\":" << fprogress
            << ",\"priority\":" << static_cast<int>(fprio) << "}";
      }
    }
    oss << "]}";
  }
  oss << "],\"resumeData\":{";
  bool first_r = true;
  for (const auto &rk : resume_map) {
    if (!first_r) oss << ",";
    first_r = false;
    oss << "\"" << json_escape(rk.first) << "\":\"" << json_escape(rk.second) << "\"";
  }
  oss << "},\"finishedTaskIds\":[";
  for (size_t i = 0; i < finished_ids.size(); ++i) {
    if (i > 0) oss << ",";
    oss << "\"" << json_escape(finished_ids[i]) << "\"";
  }
  oss << "]}";
  return dup_c_string(oss.str());
}

ORVEX_LT_API void orvex_lt_free_string(char *str) {
  std::free(str);
}

}  // extern "C"
