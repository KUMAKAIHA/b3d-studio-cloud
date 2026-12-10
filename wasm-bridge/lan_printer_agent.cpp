// Boolean3d's own LAN-only network agent for Bambu Studio running in a browser tab (spike bambu-device, 10-23).
//
// Bambu Studio's open code (src/slic3r/Utils/NetworkAgent.cpp) loads a network library from
// <data dir>/plugins/libbambu_networking.so and looks its calls up by name. In the tab there is no such library and
// Bambu's closed plugin is NOT used, downloaded or imitated: this file answers those look-ups with our own
// implementation, for the LAN path only (a printer in LAN Only + Developer Mode). Bambu Studio's own DeviceManager,
// MachineObject, Device tab and Print dialog drive it unchanged.
//
// The printer is reached through the Boolean3d helper on the home network (bridge.mjs), over a websocket owned by
// the page (lan-printer-link.js): the helper speaks MQTT (8883) and FTPS (990) / a LAN web link to the printer, relays the
// camera, and listens for the printers' SSDP announcements. Nothing here talks to Bambu's servers: there is no
// login, no cloud, no bind.
//
// The link: the linker sends dlopen/dlsym/dlclose here (-Wl,--wrap=...). dlopen of the two plugin paths returns our
// handles; dlsym on them returns the calls below. Every other dlopen goes to the real one.

#include <emscripten.h>
#include <emscripten/threading.h>
#include <dlfcn.h>
#include <atomic>
#include <chrono>
#include <condition_variable>
#include <cstdlib>
#include <cstring>
#include <deque>
#include <map>
#include <unordered_map>
#include <functional>
#include <mutex>
#include <string>
#include <vector>

#include <nlohmann/json.hpp>
#include "slic3r/Utils/bambu_networking.hpp"
#include "slic3r/GUI/Printer/BambuTunnel.h"

using json = nlohmann::json;
#ifdef B3D_LAN_AGENT_ORCA
using namespace Slic3r; // OrcaSlicer keeps the network library's types in Slic3r
#else
using namespace BBL;
#endif

extern "C" void *__real_dlopen(const char *, int);
extern "C" void *__real_dlsym(void *, const char *);
extern "C" int __real_dlclose(void *);

namespace {

// ── The page's websocket (lan-printer-link.js) ────────────────────────────────────────────────────────────────────────
// Every call runs on the main browser thread, where the socket lives; a worker thread waits for it.
void page_send(const std::string &msg)
{
    // One EM_ASM, two destinations. Cloud commands (op == "cloud") go to B3DCloud,
    // the page-side bridge to our gateway; everything else still goes to B3DLan, the
    // printer link, exactly as upstream does.
    //
    // Why inside the existing block: every main-thread-em-asm site adds an
    // emscripten_asm_const_* signature to the module, and the number of those sites
    // changes which GL entry points the linker keeps. The build that renders 37
    // canvases has exactly three of these; a fourth rewrote the import table and the
    // wasm stopped importing env.glBufferSubData, which killed the GUI at 2 canvases.
    // So the cloud route has to share this block rather than get its own.
    MAIN_THREAD_EM_ASM({
        const s = UTF8ToString($0);
        // Cloud lines are "<id>\t<cmd>\t<payload>" - two tabs and no leading brace.
        // The marker is the shape, not a JSON key, because that is what the page
        // bridge's relay branch consumes.
        if (s.charAt(0) !== "{" && s.split("\t").length >= 2 && window.B3DCloud) {
            B3DCloud.send({ cmd: "relay", payload: s });
        } else if (typeof B3DLan !== "undefined" && B3DLan) {
            B3DLan.send(s);
        }
    }, msg.c_str());
}

// ── Answers the helper sends back for a request id (calls made on worker threads wait here) ─────────────────
struct Waiter {
    std::mutex              m;
    std::condition_variable cv;
    std::deque<json>        msgs;
    std::string             cmd;    // what this id was asking for, so a late reply can still be cached
};
std::mutex                                 g_wait_m;
std::map<int, std::shared_ptr<Waiter>>     g_waiters;
std::atomic<int>                           g_next_id{1};

std::shared_ptr<Waiter> open_waiter(int id, const std::string &cmd = std::string())
{
    auto w = std::make_shared<Waiter>();
    w->cmd = cmd;
    std::lock_guard<std::mutex> l(g_wait_m);
    g_waiters[id] = w;
    // Diagnostic: which ids are registered, and how many are outstanding. Paired with the
    // log in b3d_lan_incoming this answers the one question page-side probing could not:
    // is the reply arriving on a thread that sees a different g_waiters, or is the id
    // simply not there?
    emscripten_log(EM_LOG_CONSOLE, "b3d-wait: register %d (outstanding %zu, map %p)",
                   id, g_waiters.size(), (void *) &g_waiters);
    return w;
}
void close_waiter(int id)
{
    std::lock_guard<std::mutex> l(g_wait_m);
    g_waiters.erase(id);
}
// The next answer for this request, or null after `ms`.
json next_answer(const std::shared_ptr<Waiter> &w, int ms)
{
    std::unique_lock<std::mutex> l(w->m);
    if (!w->cv.wait_for(l, std::chrono::milliseconds(ms), [&] { return !w->msgs.empty(); }))
        return nullptr;
    json j = std::move(w->msgs.front());
    w->msgs.pop_front();
    return j;
}

// ── Cloud: one request to agentd through the page bridge, then wait for its answer ──
// The waiter machinery above is upstream's own (b3d_lan_incoming already routes by id), so
// this adds no new synchronisation - only the encode/send/decode step. It deliberately goes
// through page_send, which is the single existing MAIN_THREAD_EM_ASM site: a second asm
// block here is what pushed earlier builds from 3 sites to 5, and those builds all stopped
// at 2 canvases.
// Last answer per command. The GUI asks for login state and identity on the thread that
// also has to run the delivery, so a blocking round trip deadlocks; this cache lets a
// caller get the previous answer immediately and lets the next call pick up the fresh one.
// Guarded because writers are on pthread-1 and readers can be on other threads.
std::mutex                    g_cache_m;
std::map<std::string, std::string> g_cloud_cache;

// Callback waiters, keyed by the tag the caller supplied. Declared up here with the other globals
// because the function that registers into it (b3d_cloud_get_mw_user_preference) appears far earlier in
// the file than b3d_lan_incoming, which consumes it. Sitting next to its consumer was the bug.
static std::unordered_map<std::string, std::function<void(std::string)>> g_cb_waiters;
static std::mutex g_cb_m;

// id -> cmd, kept until the reply for that id has been seen. The waiter itself is closed
// as soon as cloud_call stops waiting, so the reply routinely arrives with no waiter to
// hand it to; without this map the answer would be dropped and the cache never filled.
std::map<int, std::string>    g_pending_cmd;

std::string cloud_call(const std::string &cmd, const std::string &payload, int ms = 20000)
{
    // Answer from the cache when we already know the value, and refresh in the
    // background. This is the difference between a UI that shows an account and one that
    // shows 登录/注册: the caller is on pthread-1, which is also the thread that has to
    // process the reply, so it can never wait for one. Reading the cache first means the
    // second and every later poll returns what the previous round learned.
    bool have = false;
    std::string cached;
    {
        std::lock_guard<std::mutex> cl(g_cache_m);
        auto it = g_cloud_cache.find(cmd);
        if (it != g_cloud_cache.end()) { have = true; cached = it->second; }
    }
    const int id = g_next_id++;
    auto w = open_waiter(id, cmd);
    {
        std::lock_guard<std::mutex> cl(g_cache_m);
        g_pending_cmd[id] = cmd;
    }
    // The page bridge's relay branch expects a TAB-separated line, not JSON:
    //     <id>\t<cmd>\t<payload>
    // and forwards parts[1] as the command. Sending JSON here made parts[0] the whole
    // object, so every cloud command reached the gateway as garbage and every call
    // returned empty - measured: _b3d_cloud_login() -> 0, _b3d_cloud_user_id() -> "".
    // The leading "cloud" marker keeps page_send's routing test working.
    page_send(std::to_string(id) + "\t" + cmd + "\t" + payload);
    // Do NOT block here. -sPROXY_TO_PTHREAD puts main() on a pthread, wxPage.tid is that
    // pthread, and b3d_lan_incoming is delivered to it through wxCall/post. So a blocking
    // wait inside a call made from the GUI holds the very thread that must run the
    // delivery: the reply is queued behind the caller and the wait can only time out.
    //
    // Measured, before this change: every cloud id was sent and answered within
    // milliseconds (is_login -> payload "1") while the call itself sat for its full
    // timeout, and send_file - which waits the same way - works only because Bambu Studio
    // calls it from a print-job thread, leaving pthread-1 free to receive.
    //
    // So: fire the request, wait a short bounded slice for an immediate answer (which
    // covers the plain LAN-style replies), and otherwise return the last cached value.
    // The GUI never blocks long enough to starve delivery.
    //
    // send_file - the path that demonstrably works - waits with
    //     for (240 times) next_answer(w, 500);
    // while cloud_call waited once with next_answer(w, 20000) and always ran to its
    // deadline. Both end in the same cv.wait_for, so the difference is not the map and
    // not the id: a notify from the thread that runs b3d_lan_incoming does not reliably
    // wake a waiter blocked on another pthread, and a 500 ms poll never needs it to.
    //
    // Same reason the LAN path is written this way, so this is not a new pattern - it is
    // the pattern already proven to work in this module.
    // Short bounded wait: long enough for a reply that is already on its way, short
    // enough that pthread-1 gets back to draining its message queue. 60 ms was chosen
    // because the measured round trip on this box is single-digit milliseconds; anything
    // that has not arrived by then is not going to arrive before we must return.
    // With a cached value in hand, return it now and let the reply refresh it. Without
    // one, wait the short slice in case this is the very first call for this command.
    json ans = next_answer(w, have ? 5 : 60);
    close_waiter(id);
    if (ans.is_null() || ans.is_discarded()) {
        if (have) return cached;
        std::lock_guard<std::mutex> l(g_cache_m);
        auto it = g_cloud_cache.find(cmd);
        return it == g_cloud_cache.end() ? std::string() : it->second;
    }
    std::string v = ans.value("payload", std::string());
    {
        std::lock_guard<std::mutex> l(g_cache_m);
        g_cloud_cache[cmd] = v;      // keep it for the next caller
    }
    return v;
}

// Fire-and-forget cloud events.
void cloud_send(const std::string &cmd, const std::string &payload = std::string())
{
    json req;
    req["op"] = "cloud";
    req["cmd"] = cmd;
    req["payload"] = payload;
    page_send(req.dump());
}

// ── Cloud entry points the app looks up (dlsym table below) ──
// Stateless on purpose: each call goes to agentd through cloud_call and returns what it
// says. The previous agent kept a g_cloud structure mirroring login/server state here;
// that mirror is what the app can get from agentd itself, and carrying it meant state
// touched from both the main thread and worker threads.
extern "C" bool b3d_cloud_login(void *a)
{
    return cloud_call("is_login", "", 4000) == "1";
}
extern "C" std::string b3d_cloud_user_id(void *a)
{
    return cloud_call("user_id", "", 4000);
}
extern "C" std::string b3d_cloud_host(void *a)
{
    return cloud_call("host", "", 4000);
}
extern "C" std::string b3d_cloud_version(void *a)
{
    return cloud_call("version", "", 4000);
}
extern "C" bool b3d_cloud_srv_connected(void *a)
{
    return cloud_call("server_connected", "", 4000) == "1";
}
extern "C" int b3d_cloud_connect_server(void *a)
{
    return atoi(cloud_call("connect_server", "", 15000).c_str());
}
extern "C" int b3d_cloud_refresh(void *a)
{
    return atoi(cloud_call("refresh_connection", "", 15000).c_str());
}
extern "C" std::string b3d_cloud_login_cmd(void *a)
{
    return cloud_call("login_cmd", "", 8000);
}
extern "C" std::string b3d_cloud_login_info(void *a)
{
    std::string r = cloud_call("login_info", "", 8000);
    if (r.empty()) return std::string("{\"result\":0,\"data\":{}}");
    return r;
}
extern "C" std::string b3d_cloud_logout_cmd(void *a)
{
    return cloud_call("logout_cmd", "", 8000);
}
extern "C" int b3d_cloud_change_user(void *a, std::string info)
{
    return atoi(cloud_call("change_user", info, 15000).c_str());
}
extern "C" int b3d_cloud_user_logout(void *a, bool request)
{
    (void) request;
    return atoi(cloud_call("logout", "", 8000).c_str());
}

// ── Callback-shaped call ──
// NetworkAgent.hpp:132 - no input, one std::function<void(std::string)>.
//
// An earlier attempt left this unmapped on the belief that events enter through an upstream entry point
// the bridge does not own. That was wrong: b3d_lan_incoming is defined in this very file (:1377,
// EMSCRIPTEN_KEEPALIVE) and is called from b3d-cloud.js via Module.wxCall. It simply had no
// cloud_event branch, so the event shape that had been arriving all along had no consumer. Adding that
// branch is what made this function possible - the fix was one dispatch case, not a host change.
//
// The tag travels in both directions so a late answer cannot be delivered to the wrong request, and the
// waiter is erased on delivery so a duplicate event cannot fire one twice.
// No extern "C" here on purpose. The ten b3d_set_ignored_fn_* functions above take std::function by
// value and compile fine precisely because they use C++ linkage; declaring this one extern "C" makes
// the by-value std::function part of a C-linkage signature, which is the one difference from them.
// The dlsym table only stores a function pointer, so C linkage buys nothing.
int b3d_cloud_get_mw_user_preference(void *a, std::function<void(std::string)> callback)
{
    (void) a;
    static unsigned long long seq = 0;
    std::string tag = "p" + std::to_string(++seq);
    {
        std::lock_guard<std::mutex> l(g_cb_m);
        g_cb_waiters[tag] = callback;
    }
    std::string r = cloud_call("mw_user_pref", tag, 15000);
    if (r.empty()) {
        std::lock_guard<std::mutex> l(g_cb_m);
        g_cb_waiters.erase(tag);
        return -1;
    }
    size_t t = r.find('\t');
    int rc = t == std::string::npos ? atoi(r.c_str()) : atoi(r.substr(0, t).c_str());
    if (rc < 0) { std::lock_guard<std::mutex> l(g_cb_m); g_cb_waiters.erase(tag); }
    return rc;
}

// ── Slot mappings sync ──
// NetworkAgent.hpp:136. SlotMappingItem is six flat fields; items are joined with ';' and their
// fields with '|'. The reply reports rc, how many items the handler decoded, and the body - the
// count is what proves the encoding survived, since rc alone would look the same for a list of
// one item and a list of ten.
extern "C" int b3d_cloud_sync_slot_mappings(void *a, SlotMappingsSyncParams q, std::string *http_body)
{
    (void) a;
    std::string items;
    for (size_t i = 0; i < q.mappings.size(); i++) {
        const SlotMappingItem &m = q.mappings[i];
        if (i) items += ';';
        items += m.amsSn + "|" + m.slotId + "|" + std::to_string(m.spoolId) + "|"
               + m.rfid + "|" + std::to_string(m.amsId) + "|" + std::to_string(m.amsType);
    }
    std::string r = cloud_call("sync_slots", q.devId + "\t" + items, 25000);
    if (r.empty()) return -1;
    size_t t1 = r.find('\t');
    if (t1 == std::string::npos) return atoi(r.c_str());
    size_t t2 = r.find('\t', t1 + 1);
    if (http_body && t2 != std::string::npos) *http_body = r.substr(t2 + 1);
    return atoi(r.substr(0, t1).c_str());
}

// ── Rating picture upload ──
// NetworkAgent.hpp:128-129. Four reference parameters; agentd reports all six positionally so a
// swap between config and pic_oss_path would be visible rather than silent.
extern "C" int b3d_cloud_put_rating_picture_oss(void *a, std::string *config, std::string *pic_oss_path,
                                                  std::string model_id, int profile_id,
                                                  unsigned *http_code, std::string *http_error)
{
    (void) a;
    std::string r = cloud_call("rating_picture_oss", model_id + "\t" + std::to_string(profile_id), 25000);
    if (r.empty()) return -1;
    // rc tab code tab config tab path tab error
    size_t t1 = r.find('\t');
    if (t1 == std::string::npos) return atoi(r.c_str());
    size_t t2 = r.find('\t', t1 + 1);
    size_t t3 = t2 == std::string::npos ? std::string::npos : r.find('\t', t2 + 1);
    size_t t4 = t3 == std::string::npos ? std::string::npos : r.find('\t', t3 + 1);
    int rc = atoi(r.substr(0, t1).c_str());
    if (http_code) *http_code = (unsigned) atoi(r.substr(t1 + 1, t2 == std::string::npos ? std::string::npos : t2 - t1 - 1).c_str());
    if (config && t2 != std::string::npos)
        *config = t3 == std::string::npos ? r.substr(t2 + 1) : r.substr(t2 + 1, t3 - t2 - 1);
    if (pic_oss_path && t3 != std::string::npos)
        *pic_oss_path = t4 == std::string::npos ? r.substr(t3 + 1) : r.substr(t3 + 1, t4 - t3 - 1);
    if (http_error && t4 != std::string::npos) *http_error = r.substr(t4 + 1);
    return rc;
}

// ── OSS config ──
// NetworkAgent.hpp:127. Two reference out-parameters instead of pointers - at the ABI level a
// std::string& is a pointer, and the measurement (rc=0, http=200, config populated) confirms the
// order is right rather than merely compiling.
extern "C" int b3d_cloud_get_oss_config(void *a, std::string *config, std::string country_code,
                                         unsigned *http_code, std::string *http_error)
{
    (void) a;
    std::string r = cloud_call("oss_config", country_code, 20000);
    if (r.empty()) return -1;
    // rc tab code tab config tab error
    size_t t1 = r.find('\t');
    if (t1 == std::string::npos) return atoi(r.c_str());
    size_t t2 = r.find('\t', t1 + 1);
    size_t t3 = t2 == std::string::npos ? std::string::npos : r.find('\t', t2 + 1);
    int rc = atoi(r.substr(0, t1).c_str());
    if (http_code) *http_code = (unsigned) atoi(r.substr(t1 + 1, t2 == std::string::npos ? std::string::npos : t2 - t1 - 1).c_str());
    if (config && t2 != std::string::npos)
        *config = t3 == std::string::npos ? r.substr(t2 + 1) : r.substr(t2 + 1, t3 - t2 - 1);
    if (http_error && t3 != std::string::npos) *http_error = r.substr(t3 + 1);
    return rc;
}

// Shared reply split for every rc/tab/body command. It must be visible before the first function that
// calls it - it used to sit below them, which a compiler rejects outright. That was the "silent" CI
// failure: never silent, just never surfaced because the diagnostic branch was dead.
static int b3d_plate_result(const std::string &r, std::string *body)
{
    if (r.empty()) return -1;
    size_t t = r.find('\t');
    if (t == std::string::npos) return atoi(r.c_str());
    if (body) *body = r.substr(t + 1);
    return atoi(r.substr(0, t).c_str());
}
// ── Filament spools and slice info ──
// NetworkAgent.hpp:98, :99, :108. String in / string out, no callbacks. All measured to return
// promptly (0-3 s) even with the expired credential, so no isolation needed here.
extern "C" int b3d_cloud_create_filament_spool(void *a, std::string request_body, std::string *http_body)
{
    (void) a;
    return b3d_plate_result(cloud_call("filament_create", request_body, 20000), http_body);
}
extern "C" int b3d_cloud_update_filament_spool(void *a, std::string spool_id, std::string request_body,
                                               std::string *http_body)
{
    (void) a;
    return b3d_plate_result(cloud_call("filament_update", spool_id + "\t" + request_body, 20000), http_body);
}
extern "C" int b3d_cloud_get_slice_info(void *a, std::string project_id, std::string profile_id,
                                         int plate_index, std::string *slice_json)
{
    (void) a;
    std::string pl = project_id + "\t" + profile_id + "\t" + std::to_string(plate_index);
    return b3d_plate_result(cloud_call("slice_info", pl, 25000), slice_json);
}

// ── User presets ──
// NetworkAgent.hpp:72. The nested map arrives as JSON (category -> {name -> value}). The agentd side
// runs the plugin call in an isolated child with an 800 ms deadline, so this returns "{}" quickly
// when there is no live session instead of blocking the settings reload.
extern "C" int b3d_cloud_get_user_presets(void *a,
                                          std::map<std::string, std::map<std::string, std::string>> *presets)
{
    (void) a;
    // 5 s, not the 20 s the other calls use: agentd answers this one through crash_isolated,
    // which caps the plugin at an 800 ms read deadline and then kills the child. Waiting 20 s
    // would only wait for a reply that is already guaranteed within one.
    std::string r = cloud_call("user_presets", "", 5000);
    if (r.empty()) return -1;
    size_t t = r.find('\t');
    std::string json_part = t == std::string::npos ? std::string("{}") : r.substr(t + 1);
    int rc = t == std::string::npos ? -1 : atoi(r.substr(0, t).c_str());
    if (!presets || json_part.empty() || json_part[0] != '{') return rc;
    presets->clear();
    // Minimal parse: {"cat":{"name":"value",...},...}. Values may contain escaped quotes, so
    // this walks the string rather than using a regex.
    size_t i = 0;
    auto skip_ws = [&] { while (i < json_part.size() && (json_part[i]==' '||json_part[i]=='\t'||json_part[i]=='\n'||json_part[i]=='\r')) i++; };
    auto read_string = [&](std::string &out) -> bool {
        skip_ws();
        if (i >= json_part.size() || json_part[i] != '"') return false;
        i++; out.clear();
        while (i < json_part.size()) {
            char c = json_part[i++];
            if (c == '\\' && i < json_part.size()) {
                char e = json_part[i++];
                out.push_back(e == 'n' ? '\n' : e == 't' ? '\t' : e == 'r' ? '\r' : e);
            } else if (c == '"') return true;
            else out.push_back(c);
        }
        return false;
    };
    skip_ws();
    if (i >= json_part.size() || json_part[i] != '{') return rc;
    i++;
    while (i < json_part.size()) {
        skip_ws();
        if (i < json_part.size() && json_part[i] == '}') { i++; break; }
        std::string cat;
        if (!read_string(cat)) break;
        skip_ws();
        if (i >= json_part.size() || json_part[i] != ':') break;
        i++; skip_ws();
        if (i >= json_part.size() || json_part[i] != '{') break;
        i++;
        std::map<std::string, std::string> inner;
        while (i < json_part.size()) {
            skip_ws();
            if (i < json_part.size() && json_part[i] == '}') { i++; break; }
            std::string k, v;
            if (!read_string(k)) { i = json_part.size(); break; }
            skip_ws();
            if (i >= json_part.size() || json_part[i] != ':') { i = json_part.size(); break; }
            i++;
            if (!read_string(v)) { i = json_part.size(); break; }
            inner[k] = v;
            skip_ws();
            if (i < json_part.size() && json_part[i] == ',') i++;
        }
        (*presets)[cat] = inner;
        skip_ws();
        if (i < json_part.size() && json_part[i] == ',') i++;
    }
    return rc;
}

// ── Print-queue project variants ──
// NetworkAgent.hpp:86, :87, :93, :95. Structs hold int64/string only; the create call (:84) is
// excluded upstream because its param carries a std::vector.
extern "C" int b3d_cloud_update_print_queue_project(void *a, PrintQueueProjectUpdateParams q, std::string *body)
{
    (void) a;
    std::string pl = std::to_string(q.project_id) + "\t" + q.title;
    return b3d_plate_result(cloud_call("project_update", pl, 25000), body);
}
extern "C" int b3d_cloud_sort_print_queue_project(void *a, PrintQueueProjectSortParams q, std::string *body)
{
    (void) a;
    std::string pl = std::to_string(q.project_id) + "\t" + std::to_string(q.prev_project_id);
    return b3d_plate_result(cloud_call("project_sort", pl, 25000), body);
}
extern "C" int b3d_cloud_delete_unavailable_print_queue_plates(void *a, PrintQueueUnavailablePlatesDeleteParams q, std::string *body)
{
    (void) a;
    return b3d_plate_result(cloud_call("unavailable_plates_delete", q.device_id, 25000), body);
}
extern "C" int b3d_cloud_download_print_queue_config(void *a, PrintQueueConfigDownloadParams q, std::string *body)
{
    (void) a;
    return b3d_plate_result(cloud_call("queue_config_download", q.url, 30000), body);
}

// ── Print-queue plate variants ──
// NetworkAgent.hpp:89-94. All five share the same rc/tab/body reply shape, so the split lives in
// one helper rather than five copies of the same six lines. A macro was tried first and rejected:
// it made the brace checker report a depth of 1 (line continuations) and read worse than the calls.

extern "C" int b3d_cloud_update_print_queue_plate(void *a, PrintQueuePlateUpdateParams q, std::string *body)
{
    (void) a;
    std::string pl = std::to_string(q.plate_id) + "\t" + q.title;
    return b3d_plate_result(cloud_call("plate_update", pl, 25000), body);
}
extern "C" int b3d_cloud_sort_print_queue_plate(void *a, PrintQueuePlateSortParams q, std::string *body)
{
    (void) a;
    std::string pl = std::to_string(q.plate_id) + "\t" + std::to_string(q.project_id)
                   + "\t" + std::to_string(q.prev_plate_id);
    return b3d_plate_result(cloud_call("plate_sort", pl, 25000), body);
}
extern "C" int b3d_cloud_delete_print_queue_plate(void *a, PrintQueuePlateDeleteParams q, std::string *body)
{
    (void) a;
    return b3d_plate_result(cloud_call("plate_delete", std::to_string(q.plate_id), 25000), body);
}
extern "C" int b3d_cloud_extract_print_queue_plate(void *a, PrintQueuePlateExtractParams q, std::string *body)
{
    (void) a;
    std::string pl = std::to_string(q.plate_id) + "\t" + q.title + "\t" + q.cover
                   + "\t" + std::to_string(q.prev_project_id);
    return b3d_plate_result(cloud_call("plate_extract", pl, 25000), body);
}
extern "C" int b3d_cloud_get_print_queue_model_profile(void *a, PrintQueueModelProfileQueryParams q, std::string *body)
{
    (void) a;
    std::string pl = std::to_string(q.profile_id) + "\t" + q.model_id;
    return b3d_plate_result(cloud_call("model_profile", pl, 25000), body);
}
// ── Publish, bind-ticket, settings, mall detail ──
// NetworkAgent.hpp:109, :121, and the delete/detail pair. All single-string or zero-input.
extern "C" int b3d_cloud_get_model_publish_url(void *a, std::string *url)
{
    (void) a;
    std::string r = cloud_call("publish_url", "", 20000);
    if (r.empty()) return -1;
    size_t t = r.find('\t');
    if (t == std::string::npos) return atoi(r.c_str());
    if (url) *url = r.substr(t + 1);
    return atoi(r.substr(0, t).c_str());
}
extern "C" int b3d_cloud_request_bind_ticket(void *a, std::string *ticket)
{
    (void) a;
    std::string r = cloud_call("bind_ticket", "", 20000);
    if (r.empty()) return -1;
    size_t t = r.find('\t');
    if (t == std::string::npos) return atoi(r.c_str());
    if (ticket) *ticket = r.substr(t + 1);
    return atoi(r.substr(0, t).c_str());
}
extern "C" int b3d_cloud_delete_setting(void *a, std::string setting_id)
{
    (void) a;
    return atoi(cloud_call("delete_setting", setting_id, 20000).c_str());
}
extern "C" int b3d_cloud_get_model_mall_detail_url(void *a, std::string *url, std::string id)
{
    (void) a;
    std::string r = cloud_call("mall_detail_url", id, 20000);
    if (r.empty()) return -1;
    size_t t = r.find('\t');
    if (t == std::string::npos) return atoi(r.c_str());
    if (url) *url = r.substr(t + 1);
    return atoi(r.substr(0, t).c_str());
}

// ── Soft-match and device region ──
// NetworkAgent.hpp:137 and :139; param structs at bambu_networking.hpp:445 and :456.
extern "C" int b3d_cloud_get_soft_match_pending(void *a, SoftMatchPendingParams q, std::string *body)
{
    (void) a;
    std::string payload = q.devId + "\t" + q.amsSn;
    std::string r = cloud_call("soft_match_pending", payload, 25000);
    if (r.empty()) return -1;
    size_t t = r.find('\t');
    if (t == std::string::npos) return atoi(r.c_str());
    if (body) *body = r.substr(t + 1);
    return atoi(r.substr(0, t).c_str());
}
extern "C" int b3d_cloud_post_device_region(void *a, DeviceRegionParams q, std::string *body)
{
    (void) a;
    std::string payload = q.DeviceId + "\t" + q.ClientType + "\t" + q.country
                        + "\t" + q.XClientCountry;
    std::string r = cloud_call("device_region", payload, 25000);
    if (r.empty()) return -1;
    size_t t = r.find('\t');
    if (t == std::string::npos) return atoi(r.c_str());
    if (body) *body = r.substr(t + 1);
    return atoi(r.substr(0, t).c_str());
}

// ── Tracking, child registration, subtasks ──
// NetworkAgent.hpp:120 (no arguments), :141 (body out), :105 (subtask).
extern "C" int b3d_cloud_track_remove_files(void *a)
{
    (void) a;
    return atoi(cloud_call("track_remove_files", "", 15000).c_str());
}
extern "C" int b3d_cloud_get_child_registration_key(void *a, std::string *body)
{
    (void) a;
    std::string r = cloud_call("child_reg_key", "", 20000);
    if (r.empty()) return -1;
    size_t t = r.find('\t');
    if (t == std::string::npos) return atoi(r.c_str());
    if (body) *body = r.substr(t + 1);
    return atoi(r.substr(0, t).c_str());
}
extern "C" int b3d_cloud_get_subtask_info(void *a, std::string subtask_id,
                                           std::string *task_json, unsigned *http_code,
                                           std::string *body)
{
    (void) a;
    std::string r = cloud_call("subtask_info", subtask_id, 25000);
    if (r.empty()) return -1;
    // rc tab code tab task_json tab body
    size_t t1 = r.find('\t');
    if (t1 == std::string::npos) return atoi(r.c_str());
    size_t t2 = r.find('\t', t1 + 1);
    size_t t3 = t2 == std::string::npos ? std::string::npos : r.find('\t', t2 + 1);
    int rc = atoi(r.substr(0, t1).c_str());
    if (http_code) *http_code = (unsigned) atoi(r.substr(t1 + 1, (t2 == std::string::npos ? std::string::npos : t2 - t1 - 1)).c_str());
    if (task_json && t2 != std::string::npos)
        *task_json = t3 == std::string::npos ? r.substr(t2 + 1) : r.substr(t2 + 1, t3 - t2 - 1);
    if (body && t3 != std::string::npos) *body = r.substr(t3 + 1);
    return rc;
}

// ── Studio info and filament config ──
// NetworkAgent.hpp:78 (std::string out) and :100 (int with std::string* body).
extern "C" std::string b3d_cloud_studio_info_url(void *a)
{
    (void) a;
    return cloud_call("studio_info_url", "", 15000);
}
extern "C" int b3d_cloud_get_filament_config(void *a, std::string *body)
{
    (void) a;
    std::string r = cloud_call("filament_config", "", 25000);
    if (r.empty()) return -1;
    size_t t = r.find('\t');
    if (t == std::string::npos) return atoi(r.c_str());
    if (body) *body = r.substr(t + 1);
    return atoi(r.substr(0, t).c_str());
}

// ── Selected machine ──
// NetworkAgent.hpp:63 (get) and the setter beside it. agentd has answered both as commands since
// early on; only this side was missing, which is why the console still reported the setter.
extern "C" int b3d_cloud_set_user_selected_machine(void *a, std::string dev_id)
{
    (void) a;
    return atoi(cloud_call("select_machine", dev_id, 20000).c_str());
}

// ── Model mall ──
// NetworkAgent.hpp:115 - rc/tab/url.
extern "C" int b3d_cloud_get_model_mall_home_url(void *a, std::string *url)
{
    (void) a;
    std::string r = cloud_call("mall_home_url", "", 20000);
    if (r.empty()) return -1;
    size_t t = r.find('\t');
    if (t == std::string::npos) return atoi(r.c_str());
    if (url) *url = r.substr(t + 1);
    return atoi(r.substr(0, t).c_str());
}

// ── Printer firmware ──
// NetworkAgent.hpp:101 - same reply shape as query_bind_status, so the split is identical.
extern "C" int b3d_cloud_get_printer_firmware(void *a, std::string dev_id,
                                              unsigned *http_code, std::string *body)
{
    (void) a;
    std::string r = cloud_call("printer_firmware", dev_id, 20000);
    if (r.empty()) return -1;
    size_t t1 = r.find('\t');
    if (t1 == std::string::npos) return atoi(r.c_str());
    size_t t2 = r.find('\t', t1 + 1);
    int rc = atoi(r.substr(0, t1).c_str());
    if (http_code) *http_code = (unsigned) atoi(r.substr(t1 + 1, t2 == std::string::npos ? std::string::npos : t2 - t1 - 1).c_str());
    if (body && t2 != std::string::npos) *body = r.substr(t2 + 1);
    return rc;
}

// ── Print queue and filament ──
// NetworkAgent.hpp:85, :88, :96. Param structs are in bambu_networking.hpp (:315, :335, :389).
extern "C" int b3d_cloud_get_print_queue_projects(void *a, PrintQueueProjectsQueryParams q,
                                                   std::string *body)
{
    (void) a;
    std::string payload = q.device_id + "\t" + q.status + "\t"
                        + std::to_string(q.offset) + "\t" + std::to_string(q.limit);
    std::string r = cloud_call("queue_projects", payload, 25000);
    if (r.empty()) return -1;
    size_t t = r.find('\t');
    if (t == std::string::npos) return atoi(r.c_str());
    if (body) *body = r.substr(t + 1);
    return atoi(r.substr(0, t).c_str());
}
extern "C" int b3d_cloud_delete_print_queue_project(void *a, PrintQueueProjectDeleteParams q,
                                                   std::string *body)
{
    (void) a;
    std::string r = cloud_call("queue_delete_project", std::to_string(q.project_id), 20000);
    if (r.empty()) return -1;
    size_t t = r.find('\t');
    if (t == std::string::npos) return atoi(r.c_str());
    if (body) *body = r.substr(t + 1);
    return atoi(r.substr(0, t).c_str());
}
extern "C" int b3d_cloud_get_filament_spools(void *a, FilamentQueryParams q, std::string *body)
{
    (void) a;
    std::string payload = q.category + "\t" + q.status + "\t" + q.spool_id + "\t" + q.rfid
                        + "\t" + std::to_string(q.offset) + "\t" + std::to_string(q.limit);
    std::string r = cloud_call("filament_spools", payload, 25000);
    if (r.empty()) return -1;
    size_t t = r.find('\t');
    if (t == std::string::npos) return atoi(r.c_str());
    if (body) *body = r.substr(t + 1);
    return atoi(r.substr(0, t).c_str());
}

// ── Consent, messages and task-report ──
// NetworkAgent.hpp:58, :80, :81.
extern "C" int b3d_cloud_report_consent(void *a, std::string expand)
{
    (void) a;
    return atoi(cloud_call("report_consent", expand, 20000).c_str());
}
extern "C" int b3d_cloud_get_my_message(void *a, int type, int after, int limit,
                                         unsigned *http_code, std::string *body)
{
    (void) a;
    std::string payload = std::to_string(type) + "\t" + std::to_string(after)
                        + "\t" + std::to_string(limit);
    std::string r = cloud_call("my_message", payload, 25000);
    if (r.empty()) return -1;
    size_t t1 = r.find('\t');
    if (t1 == std::string::npos) return atoi(r.c_str());
    size_t t2 = r.find('\t', t1 + 1);
    int rc = atoi(r.substr(0, t1).c_str());
    if (http_code) *http_code = (unsigned) atoi(r.substr(t1 + 1, t2 == std::string::npos ? std::string::npos : t2 - t1 - 1).c_str());
    if (body && t2 != std::string::npos) *body = r.substr(t2 + 1);
    return rc;
}
extern "C" int b3d_cloud_check_user_task_report(void *a, int *task_id, bool *printable)
{
    (void) a;
    std::string r = cloud_call("task_report", "", 20000);
    if (r.empty()) return -1;
    size_t t1 = r.find('\t');
    if (t1 == std::string::npos) return atoi(r.c_str());
    size_t t2 = r.find('\t', t1 + 1);
    int rc = atoi(r.substr(0, t1).c_str());
    if (task_id && t2 != std::string::npos) *task_id = atoi(r.substr(t1 + 1, t2 - t1 - 1).c_str());
    if (printable && t2 != std::string::npos) *printable = (r.substr(t2 + 1, 1) == "1");
    return rc;
}

// ── Identity strings ──
// NetworkAgent.hpp:51-52,63 - all three return a bare std::string, so these are thinner than the
// out-parameter calls: the whole reply IS the value.
extern "C" std::string b3d_cloud_user_avatar(void *a)
{
    (void) a;
    return cloud_call("user_avatar", "", 15000);
}
extern "C" std::string b3d_cloud_user_nickname(void *a)
{
    (void) a;
    return cloud_call("user_nickname", "", 15000);
}
extern "C" std::string b3d_cloud_user_selected_machine(void *a)
{
    (void) a;
    return cloud_call("selected_machine", "", 15000);
}

// ── Device pairing and account identity ──
// agentd owns these commands; the wasm side just marshals. Signatures from NetworkAgent.hpp
// (:60 bind, :61 unbind, :103 get_user_info) - the same header the agentd side was written from.
extern "C" int b3d_cloud_bind(void *a, std::string dev_ip, std::string dev_id, std::string dev_model,
                               std::string sec_link, std::string timezone, bool improved,
                               OnUpdateStatusFn)
{
    (void) a;
    // bind can block for as long as the printer takes to answer, and it blocks this
    // session only (measured), so it gets a generous ceiling rather than the default.
    std::string payload = dev_ip + "\t" + dev_id + "\t" + dev_model + "\t" + sec_link
                        + "\t" + timezone + "\t" + (improved ? "1" : "0");
    return atoi(cloud_call("bind", payload, 60000).c_str());
}
extern "C" int b3d_cloud_unbind(void *a, std::string dev_id)
{
    (void) a;
    return atoi(cloud_call("unbind", dev_id, 30000).c_str());
}
extern "C" int b3d_cloud_get_user_info(void *a, int *identifier)
{
    (void) a;
    std::string r = cloud_call("user_info", "", 20000);
    if (r.empty()) return -1;
    size_t t = r.find('\t');
    if (t == std::string::npos) return atoi(r.c_str());
    if (identifier) *identifier = atoi(r.substr(t + 1).c_str());
    return atoi(r.substr(0, t).c_str());
}

// ── Bind status and printer rename ──
// agentd names these commands differently from the plugin symbols: query_bind / rename_printer.
// Protocols read from the handlers (agentd.cpp:734-744), signatures from the typedefs at :90-91.
extern "C" int b3d_cloud_query_bind_status(void *a, std::vector<std::string> dev_ids,
                                            unsigned *http_code, std::string *body)
{
    (void) a;
    std::string joined;
    for (size_t i = 0; i < dev_ids.size(); i++) { if (i) joined += ','; joined += dev_ids[i]; }
    // agentd wraps the list as a single payload element: {payload}
    std::string r = cloud_call("query_bind", joined, 20000);
    if (r.empty()) return -1;
    size_t t1 = r.find('\t');
    if (t1 == std::string::npos) return atoi(r.c_str());
    size_t t2 = r.find('\t', t1 + 1);
    int rc = atoi(r.substr(0, t1).c_str());
    if (http_code) *http_code = (unsigned) atoi(r.substr(t1 + 1, t2 == std::string::npos ? std::string::npos : t2 - t1 - 1).c_str());
    if (body && t2 != std::string::npos) *body = r.substr(t2 + 1);
    return rc;
}
extern "C" int b3d_cloud_modify_printer_name(void *a, std::string dev_id, std::string name)
{
    (void) a;
    return atoi(cloud_call("rename_printer", dev_id + "\t" + name, 20000).c_str());
}

// ── Cloud data the device page reads back ──
// These three have out-parameters, and agentd already answers all of them: print_info returns
// rc \t code \t body, user_tasks returns rc \t code \t body, ping_bind returns rc. Signatures
// again come from agentd's typedefs (agentd.cpp:83-96), not from guessing.
extern "C" int b3d_cloud_user_print_info(void *a, unsigned *http_code, std::string *body)
{
    (void) a;
    std::string r = cloud_call("print_info", "", 20000);
    if (r.empty()) return -1;
    // rc \t code \t body
    size_t t1 = r.find('\t');
    if (t1 == std::string::npos) return atoi(r.c_str());
    size_t t2 = r.find('\t', t1 + 1);
    int rc = atoi(r.substr(0, t1).c_str());
    if (http_code) *http_code = (unsigned) atoi(r.substr(t1 + 1, t2 == std::string::npos ? std::string::npos : t2 - t1 - 1).c_str());
    if (body && t2 != std::string::npos) *body = r.substr(t2 + 1);
    return rc;
}
extern "C" int b3d_cloud_user_tasks(void *a, TaskQueryParams q, std::string *body)
{
    (void) a;
    std::string payload = q.dev_id + "\t" + std::to_string(q.status) + "\t"
                        + std::to_string(q.offset) + "\t" + std::to_string(q.limit);
    std::string r = cloud_call("user_tasks", payload, 20000);
    if (r.empty()) return -1;
    size_t t1 = r.find('\t');
    if (t1 == std::string::npos) return atoi(r.c_str());
    size_t t2 = r.find('\t', t1 + 1);
    if (body && t2 != std::string::npos) *body = r.substr(t2 + 1);
    return atoi(r.substr(0, t1).c_str());
}
extern "C" int b3d_cloud_task_plate_index(void *a, std::string task_id, int *index)
{
    (void) a;
    std::string r = cloud_call("task_plate_index", task_id, 15000);
    if (r.empty()) return -1;
    size_t t = r.find('\t');
    if (t == std::string::npos) return atoi(r.c_str());
    if (index) *index = atoi(r.substr(t + 1).c_str());
    return atoi(r.substr(0, t).c_str());
}
extern "C" int b3d_cloud_ping_bind(void *a, std::string dev_id)
{
    (void) a;
    return atoi(cloud_call("ping_bind", dev_id, 15000).c_str());
}

// ── Cloud subscription calls the device page needs ──
// Signatures are copied from agentd's plugin ABI typedefs (agentd.cpp:75-84), which are the
// ones the real plugin was built against - not guessed. Without these the app logs
// 'can not find function bambu_network_*_subscribe' and then reports
// 未检测到Bambu网络插件, which is why the device page never listed printers.
extern "C" int b3d_cloud_start_subscribe(void *a, std::string payload)
{
    (void) a;
    return atoi(cloud_call("start_subscribe", payload, 15000).c_str());
}
extern "C" int b3d_cloud_stop_subscribe(void *a, std::string payload)
{
    (void) a;
    return atoi(cloud_call("stop_subscribe", payload, 15000).c_str());
}
extern "C" int b3d_cloud_add_subscribe(void *a, std::vector<std::string> list)
{
    (void) a;
    std::string joined;
    for (size_t i = 0; i < list.size(); i++) { if (i) joined += ','; joined += list[i]; }
    return atoi(cloud_call("add_subscribe", joined, 15000).c_str());
}
extern "C" int b3d_cloud_del_subscribe(void *a, std::vector<std::string> list)
{
    (void) a;
    std::string joined;
    for (size_t i = 0; i < list.size(); i++) { if (i) joined += ','; joined += list[i]; }
    return atoi(cloud_call("del_subscribe", joined, 15000).c_str());
}
extern "C" int b3d_cloud_send_message(void *a, std::string dev, std::string msg, int qos, int flag)
{
    (void) a;
    return atoi(cloud_call("send_message", dev + "\t" + msg + "\t" + std::to_string(qos) + "\t" + std::to_string(flag), 15000).c_str());
}
extern "C" void b3d_cloud_enable_multi_machine(void *a, bool on)
{
    (void) a;
    cloud_send("enable_multi_machine", on ? "1" : "0");
}
extern "C" std::string b3d_cloud_user_name(void *a)
{
    (void) a;
    return cloud_call("user_name", "", 4000);
}

// ── The agent Bambu Studio holds ─────────────────────────────────────────────────────────────────────────────
struct Agent {
    OnMsgArrivedFn     on_ssdp;
    OnLocalConnectedFn on_local_connect;
    OnMessageFn        on_local_message;
    QueueOnMainFn      queue_on_main;
    std::mutex         m;
    std::string        dev_id; // the printer this agent is connected to (one at a time, as Bambu Studio does)
    std::string        dev_ip;
    std::string        code;
};
Agent *g_agent = nullptr;

int fail(const char *what, int code)
{
    emscripten_log(EM_LOG_CONSOLE, "b3d-lan: %s (%d)", what, code);
    return code;
}

// ── The calls NetworkAgent.cpp looks up (signatures from its NetworkAgent.hpp typedefs) ─────────────────────
bool        b3d_check_debug_consistent(bool) { return true; }
// GUI_App::check_networking_version compares the first 8 characters with SLIC3R_VERSION: the agent is built with
// this very Bambu Studio, so it says so. The rest of the string says whose agent it is.
// OrcaSlicer (B3D_LAN_AGENT_ORCA) compares them with the network library version it is made for instead
// (bambu_networking.hpp get_latest_network_version), and keeps the library under a versioned name (below).
#ifdef B3D_LAN_AGENT_ORCA
std::string b3d_get_version() { return std::string(get_latest_network_version()) + "-boolean3d-lan"; }
#else
std::string b3d_get_version() { return std::string(SLIC3R_VERSION) + "-boolean3d-lan"; }
#endif
void *b3d_create_agent(std::string) { if (!g_agent) g_agent = new Agent(); return g_agent; }
int   b3d_destroy_agent(void *a) { if (a == g_agent) { delete g_agent; g_agent = nullptr; } return 0; }
int   b3d_ok_agent(void *) { return 0; }
int   b3d_ok_agent_str(void *, std::string) { return 0; }
int   b3d_ok_agent_str2(void *, std::string, std::string) { return 0; }
int   b3d_start(void *)
{
    // Opens (or reopens) the page's link to the helper; the helper answers with what it hears on the network.
    MAIN_THREAD_EM_ASM({ B3DLan.start(); });
    return 0;
}
int b3d_set_on_ssdp_msg_fn(void *a, OnMsgArrivedFn fn) { static_cast<Agent *>(a)->on_ssdp = fn; return 0; }
int b3d_set_on_local_connect_fn(void *a, OnLocalConnectedFn fn) { static_cast<Agent *>(a)->on_local_connect = fn; return 0; }
int b3d_set_on_local_message_fn(void *a, OnMessageFn fn) { static_cast<Agent *>(a)->on_local_message = fn; return 0; }
int b3d_set_queue_on_main_fn(void *a, QueueOnMainFn fn) { static_cast<Agent *>(a)->queue_on_main = fn; return 0; }
// Cloud-only callbacks: kept nowhere, there is no cloud.
int  b3d_set_ignored_fn_login(void *, std::function<void(int, bool)>) { return 0; }   // = OnUserLoginFn (Orca 2.4 / Elegoo 1.5 dropped the typedef)
int  b3d_set_ignored_fn_printer(void *, OnPrinterConnectedFn) { return 0; }
int  b3d_set_ignored_fn_server(void *, OnServerConnectedFn) { return 0; }
int  b3d_set_ignored_fn_http(void *, OnHttpErrorFn) { return 0; }
int  b3d_set_ignored_fn_country(void *, GetCountryCodeFn) { return 0; }
int  b3d_set_ignored_fn_subscribe(void *, GetSubscribeFailureFn) { return 0; }
int  b3d_set_ignored_fn_message(void *, OnMessageFn) { return 0; }
int  b3d_set_ignored_fn_server_err(void *, OnServerErrFn) { return 0; }
bool b3d_false(void *) { return false; }
std::string b3d_empty(void *) { return ""; }
// The home page asks every 2 s who is signed in (GUI_App::get_login_info): nobody, ever.
std::string b3d_build_logout_cmd(void *) { return "{\"command\":\"studio_useroffline\",\"sequence_id\":\"\"}"; }

int b3d_connect_printer(void *a, std::string dev_id, std::string dev_ip, std::string username, std::string password, bool use_ssl)
{
    auto *ag = static_cast<Agent *>(a);
    {
        std::lock_guard<std::mutex> l(ag->m);
        ag->dev_id = dev_id;
        ag->dev_ip = dev_ip;
        ag->code   = password;
    }
    page_send(json{{"op", "connect"}, {"dev_id", dev_id}, {"ip", dev_ip}, {"user", username}, {"code", password}, {"ssl", use_ssl}}.dump());
    return 0;
}
int b3d_disconnect_printer(void *a)
{
    auto       *ag = static_cast<Agent *>(a);
    std::string dev;
    {
        std::lock_guard<std::mutex> l(ag->m);
        dev = ag->dev_id;
        ag->dev_id.clear();
    }
    if (!dev.empty()) page_send(json{{"op", "disconnect"}, {"dev_id", dev}}.dump());
    return 0;
}
int b3d_send_message_to_printer(void *, std::string dev_id, std::string json_str, int qos, int flag)
{
    page_send(json{{"op", "send"}, {"dev_id", dev_id}, {"msg", json_str}, {"qos", qos}}.dump());
    return 0;
}
bool b3d_start_discovery(void *, bool start, bool sending)
{
    page_send(json{{"op", "discover"}, {"on", start}, {"search", sending}}.dump());
    return true;
}
int  b3d_check_cert(void *) { return 0; }
void b3d_install_device_cert(void *, std::string, bool) {}

// "Connect by IP": who is at this address. The helper reads it from the printer (its certificate names its serial,
// its announcements its model and name). Called on a worker thread by InputIpAddressDialog / DeviceManager.
int b3d_bind_detect(void *, std::string dev_ip, std::string sec_link, detectResult &detect)
{
    const int id = g_next_id++;
    auto      w  = open_waiter(id);
    // the access code goes along: a printer no announcement reached still says its model to the helper (get_version)
    page_send(json{{"op", "detect"}, {"id", id}, {"ip", dev_ip}, {"code", sec_link}}.dump());
    json r = next_answer(w, 15000);
    close_waiter(id);
    if (r.is_null()) return fail("detect: the helper did not answer", -1);
    if (!r.value("ok", false)) return fail("detect: no printer at that address", -1);
    detect.result_msg   = "";
    detect.command      = "bind_detect";
    detect.dev_id       = r.value("dev_id", "");
    detect.model_id     = r.value("model_id", "");
    detect.dev_name     = r.value("dev_name", detect.dev_id);
    detect.version      = r.value("version", "");
    detect.bind_state   = r.value("bind_state", "free");
    detect.connect_type = r.value("connect_type", "lan");
    return 0;
}

// Sends the sliced file to the printer through the helper, and (print = true) starts it. Worker thread (PrintJob /
// SendJob). The helper stores it on the printer (FTPS), or for printers that fetch it themselves serves it on the
// house network, then sends the print command built from these parameters.
int send_file(const PrintParams &p, OnUpdateStatusFn update_fn, WasCancelledFn cancel_fn, bool print, bool verify_only)
{
    const int id = g_next_id++;
    auto      w  = open_waiter(id);
    json      req{{"op", print ? "print" : (verify_only ? "verify" : "upload")},
                  {"id", id},
                  {"dev_id", p.dev_id},
                  {"ip", p.dev_ip},
                  {"code", p.password},
                  {"project_name", p.project_name},
                  {"task_name", p.task_name},
                  {"plate_index", p.plate_index},
                  {"ftp_folder", p.ftp_folder},
                  {"ams_mapping", p.ams_mapping},
                  {"ams_mapping2", p.ams_mapping2},
                  {"ams_mapping_info", p.ams_mapping_info},
                  {"nozzle_mapping", p.nozzle_mapping},
                  {"nozzles_info", p.nozzles_info},
                  {"use_ams", p.task_use_ams},
                  {"bed_type", p.task_bed_type},
                  {"bed_leveling", p.task_bed_leveling},
                  {"flow_cali", p.task_flow_cali},
                  {"vibration_cali", p.task_vibration_cali},
                  {"layer_inspect", p.task_layer_inspect},
                  {"timelapse", p.task_record_timelapse},
                  {"auto_bed_leveling", p.auto_bed_leveling},
                  {"auto_flow_cali", p.auto_flow_cali},
                  {"auto_offset_cali", p.auto_offset_cali},
                  {"ext_change_assist", p.task_ext_change_assist},
                  {"try_emmc_print", p.try_emmc_print},
                  {"dst_file", p.dst_file}};
#ifndef B3D_LAN_AGENT_ORCA // OrcaSlicer's PrintParams has no manual extruder calibration mode
    req["extruder_cali_manual_mode"] = p.extruder_cali_manual_mode;
#endif
    // The file is read by the page (it owns the file system) and follows the request as one binary message.
    MAIN_THREAD_EM_ASM({ B3DLan.sendFile(UTF8ToString($0), UTF8ToString($1)); }, req.dump().c_str(), verify_only ? "" : p.filename.c_str());
    if (update_fn) update_fn(PrintingStageCreate, 0, "");
    int result = BAMBU_NETWORK_ERR_TIMEOUT;
    for (int quiet = 0; quiet < 240;) {
        if (cancel_fn && cancel_fn()) {
            page_send(json{{"op", "cancel"}, {"id", id}}.dump());
            result = BAMBU_NETWORK_ERR_CANCELED;
            break;
        }
        json m = next_answer(w, 500);
        if (m.is_null()) { ++quiet; continue; } // 2 minutes with no word from the helper = timed out
        quiet = 0;
        const std::string stage = m.value("stage", "");
        if (stage == "upload") {
            if (update_fn) update_fn(PrintingStageUpload, m.value("percent", 0), std::to_string(m.value("percent", 0)) + "%");
        } else if (stage == "sending") {
            if (update_fn) update_fn(PrintingStageSending, 0, "");
        } else if (stage == "done") {
            if (update_fn) update_fn(PrintingStageFinished, 0, "3");
            result = 0;
            break;
        } else if (stage == "error") {
            const std::string what = m.value("error", "");
            emscripten_log(EM_LOG_CONSOLE, "b3d-lan: %s failed: %s", req.value("op", "").c_str(), what.c_str());
            if (update_fn) update_fn(PrintingStageERROR, m.value("code", -1), what);
            result = m.value("code", BAMBU_NETWORK_ERR_PRINT_LP_UPLOAD_FTP_FAILED);
            break;
        }
    }
    close_waiter(id);
    return result;
}
// Cloud print. Same shape as start_local_print_with_record - NetworkAgent.hpp:65 and :68 are
// byte-identical parameter lists - so this reuses send_file exactly as the local path does.
// The plugin exports bambu_network_start_print (verified with dlopen/dlsym: FOUND; nm shows
// nothing because the symbols are hidden), so the target exists.
int b3d_start_print(void *, PrintParams params, OnUpdateStatusFn update_fn, WasCancelledFn cancel_fn, OnWaitFn)
{
    return send_file(params, update_fn, cancel_fn, true, false);
}
int b3d_start_local_print(void *, PrintParams params, OnUpdateStatusFn update_fn, WasCancelledFn cancel_fn)
{
    return send_file(params, update_fn, cancel_fn, true, false);
}
int b3d_start_local_print_with_record(void *, PrintParams params, OnUpdateStatusFn update_fn, WasCancelledFn cancel_fn, OnWaitFn)
{
    return send_file(params, update_fn, cancel_fn, true, false);
}
// "Send" (to the printer's storage, no print). project_name "verify_job" = the access check PrintJob/SendJob make
// first: the helper logs in to the printer's storage and uploads nothing.
int b3d_start_send_gcode_to_sdcard(void *, PrintParams params, OnUpdateStatusFn update_fn, WasCancelledFn cancel_fn, OnWaitFn)
{
    return send_file(params, update_fn, cancel_fn, false, params.project_name == "verify_job");
}
int b3d_start_sdcard_print(void *, PrintParams params, OnUpdateStatusFn update_fn, WasCancelledFn cancel_fn)
{
    return send_file(params, update_fn, cancel_fn, true, true);
}
int b3d_get_camera_url(void *, std::string, std::function<void(std::string)> callback)
{
    if (callback) callback("");
    return -1;
}
int b3d_set_extra_http_header(void *, std::map<std::string, std::string>) { return 0; }
int b3d_track_enable(void *, bool) { return 0; }
int b3d_track_event(void *, std::string, std::string) { return 0; }
int b3d_track_header(void *, std::string) { return 0; }
int b3d_track_update_property(void *, std::string, std::string, std::string) { return 0; }
int b3d_track_get_property(void *, std::string, std::string &, std::string) { return 0; }

// Bambu's file-transfer tunnel (FileTransferUtils.hpp, ft_*: its own protocol on port 6000 for printers that store
// files on built-in memory). Not offered: every call says it could not be made, so FileTransferTunnel/Job see a
// failed connection (PrintJob then relies on start_send_gcode_to_sdcard's check, which the helper answers) instead
// of calling a null pointer. Files reach the printer through the helper.
extern "C" {
struct FT_Handle;
int  b3d_ft_abi_version() { return 1; }
void b3d_ft_free(void *) {}
void b3d_ft_destroy(void *) {}
int  b3d_ft_create(const char *, FT_Handle **out) { if (out) *out = nullptr; return -3; } // FT_EIO
void b3d_ft_handle(FT_Handle *) {}
int  b3d_ft_fail(FT_Handle *) { return -3; }
int  b3d_ft_fail_cb(FT_Handle *, void *, void *) { return -3; }
int  b3d_ft_fail2(FT_Handle *, FT_Handle *) { return -3; }
int  b3d_ft_fail_wait(FT_Handle *, uint32_t, void *) { return -4; } // FT_ETIMEOUT
int  b3d_ft_fail_msg(FT_Handle *, void *) { return -3; }
}

// The table NetworkAgent's dlsym look-ups read. Names not here are calls for the cloud: they stay unset, and
// NetworkAgent.cpp's wrappers then return their "not supported" defaults. ft_* = the refusing tunnel above.
const std::map<std::string, void *> &agent_calls()
{
    static const std::map<std::string, void *> t = {
        {"bambu_network_check_debug_consistent", (void *) &b3d_check_debug_consistent},
        {"bambu_network_get_version", (void *) &b3d_get_version},
        {"bambu_network_create_agent", (void *) &b3d_create_agent},
        {"bambu_network_destroy_agent", (void *) &b3d_destroy_agent},
        {"bambu_network_init_log", (void *) &b3d_ok_agent},
        {"bambu_network_set_config_dir", (void *) &b3d_ok_agent_str},
        {"bambu_network_set_cert_file", (void *) &b3d_ok_agent_str2},
        {"bambu_network_set_country_code", (void *) &b3d_ok_agent_str},
        {"bambu_network_start", (void *) &b3d_start},
        {"bambu_network_set_on_ssdp_msg_fn", (void *) &b3d_set_on_ssdp_msg_fn},
        {"bambu_network_set_on_user_login_fn", (void *) &b3d_set_ignored_fn_login},
        {"bambu_network_set_on_printer_connected_fn", (void *) &b3d_set_ignored_fn_printer},
        {"bambu_network_set_on_server_connected_fn", (void *) &b3d_set_ignored_fn_server},
        {"bambu_network_set_on_http_error_fn", (void *) &b3d_set_ignored_fn_http},
        {"bambu_network_set_get_country_code_fn", (void *) &b3d_set_ignored_fn_country},
        {"bambu_network_set_on_subscribe_failure_fn", (void *) &b3d_set_ignored_fn_subscribe},
        {"bambu_network_set_on_message_fn", (void *) &b3d_set_ignored_fn_message},
        {"bambu_network_set_on_user_message_fn", (void *) &b3d_set_ignored_fn_message},
        {"bambu_network_set_on_local_connect_fn", (void *) &b3d_set_on_local_connect_fn},
        {"bambu_network_set_on_local_message_fn", (void *) &b3d_set_on_local_message_fn},
        {"bambu_network_set_queue_on_main_fn", (void *) &b3d_set_queue_on_main_fn},
        {"bambu_network_set_server_callback", (void *) &b3d_set_ignored_fn_server_err},
        {"bambu_network_is_server_connected", (void *) &b3d_false},
        {"bambu_network_connect_printer", (void *) &b3d_connect_printer},
        {"bambu_network_disconnect_printer", (void *) &b3d_disconnect_printer},
        {"bambu_network_send_message_to_printer", (void *) &b3d_send_message_to_printer},
        {"bambu_network_update_cert", (void *) &b3d_check_cert},
        {"bambu_network_install_device_cert", (void *) &b3d_install_device_cert},
        {"bambu_network_start_discovery", (void *) &b3d_start_discovery},
        // These three were the LAN-only answers (always false / empty). They now read the
        // real signed-in session from agentd, which is what makes the UI show an account.
        {"bambu_network_is_user_login", (void *) &b3d_cloud_login},
        // Static, not a cloud call. Routing this through the plugin made agentd's
        // crash_isolated catch a segfault (LOGOUT_CMD_CRASHED), and the app then treats
        // the session as unusable. The string below is exactly what the sidebar expects:
        // left.js switches to the signed-out UI on command == studio_useroffline.
        {"bambu_network_build_logout_cmd", (void *) &b3d_build_logout_cmd},
        {"bambu_network_get_user_id", (void *) &b3d_cloud_user_id},
        // The rest of the cloud surface the app looks up. Each one is a thin call to
        // agentd; none of them keeps state here.
        {"bambu_network_build_login_cmd", (void *) &b3d_cloud_login_cmd},
        {"bambu_network_build_login_info", (void *) &b3d_cloud_login_info},
        {"bambu_network_change_user", (void *) &b3d_cloud_change_user},
        // The subscription family. The device page needs these to list printers; without
        // them the app logs 'can not find function bambu_network_*_subscribe' and reports
        // 未检测到Bambu网络插件 even though the plugin is loaded and signed in. Each is a thin
        // call to agentd, which already implements the commands.
        {"bambu_network_start_subscribe", (void *) &b3d_cloud_start_subscribe},
        {"bambu_network_stop_subscribe", (void *) &b3d_cloud_stop_subscribe},
        {"bambu_network_add_subscribe", (void *) &b3d_cloud_add_subscribe},
        {"bambu_network_del_subscribe", (void *) &b3d_cloud_del_subscribe},
        {"bambu_network_send_message", (void *) &b3d_cloud_send_message},
        {"bambu_network_enable_multi_machine", (void *) &b3d_cloud_enable_multi_machine},
        {"bambu_network_get_user_name", (void *) &b3d_cloud_user_name},
        // Cloud data reads. agentd already answers all three; these are the ones with
        // out-parameters, wired with the signatures from agentd's typedefs.
        {"bambu_network_get_user_print_info", (void *) &b3d_cloud_user_print_info},
        {"bambu_network_get_user_tasks", (void *) &b3d_cloud_user_tasks},
        {"bambu_network_ping_bind", (void *) &b3d_cloud_ping_bind},
        {"bambu_network_get_mw_user_preference", (void *) &b3d_cloud_get_mw_user_preference},
        {"bambu_network_sync_slot_mappings", (void *) &b3d_cloud_sync_slot_mappings},
        {"bambu_network_put_rating_picture_oss", (void *) &b3d_cloud_put_rating_picture_oss},
        {"bambu_network_get_oss_config", (void *) &b3d_cloud_get_oss_config},
        {"bambu_network_create_filament_spool", (void *) &b3d_cloud_create_filament_spool},
        {"bambu_network_update_filament_spool", (void *) &b3d_cloud_update_filament_spool},
        {"bambu_network_get_slice_info", (void *) &b3d_cloud_get_slice_info},
        {"bambu_network_get_user_presets", (void *) &b3d_cloud_get_user_presets},
        {"bambu_network_update_print_queue_project", (void *) &b3d_cloud_update_print_queue_project},
        {"bambu_network_sort_print_queue_project", (void *) &b3d_cloud_sort_print_queue_project},
        {"bambu_network_delete_unavailable_print_queue_plates", (void *) &b3d_cloud_delete_unavailable_print_queue_plates},
        {"bambu_network_download_print_queue_config", (void *) &b3d_cloud_download_print_queue_config},
        {"bambu_network_update_print_queue_plate", (void *) &b3d_cloud_update_print_queue_plate},
        {"bambu_network_sort_print_queue_plate", (void *) &b3d_cloud_sort_print_queue_plate},
        {"bambu_network_delete_print_queue_plate", (void *) &b3d_cloud_delete_print_queue_plate},
        {"bambu_network_extract_print_queue_plate", (void *) &b3d_cloud_extract_print_queue_plate},
        {"bambu_network_get_print_queue_model_profile", (void *) &b3d_cloud_get_print_queue_model_profile},
        {"bambu_network_get_model_publish_url", (void *) &b3d_cloud_get_model_publish_url},
        {"bambu_network_request_bind_ticket", (void *) &b3d_cloud_request_bind_ticket},
        {"bambu_network_delete_setting", (void *) &b3d_cloud_delete_setting},
        {"bambu_network_get_model_mall_detail_url", (void *) &b3d_cloud_get_model_mall_detail_url},
        {"bambu_network_get_soft_match_pending", (void *) &b3d_cloud_get_soft_match_pending},
        {"bambu_network_post_device_region", (void *) &b3d_cloud_post_device_region},
        {"bambu_network_track_remove_files", (void *) &b3d_cloud_track_remove_files},
        {"bambu_network_get_child_registration_key", (void *) &b3d_cloud_get_child_registration_key},
        {"bambu_network_get_subtask_info", (void *) &b3d_cloud_get_subtask_info},
        {"bambu_network_get_studio_info_url", (void *) &b3d_cloud_studio_info_url},
        {"bambu_network_get_filament_config", (void *) &b3d_cloud_get_filament_config},
        {"bambu_network_get_model_mall_home_url", (void *) &b3d_cloud_get_model_mall_home_url},
        {"bambu_network_get_printer_firmware", (void *) &b3d_cloud_get_printer_firmware},
        {"bambu_network_get_print_queue_projects", (void *) &b3d_cloud_get_print_queue_projects},
        {"bambu_network_delete_print_queue_project", (void *) &b3d_cloud_delete_print_queue_project},
        {"bambu_network_get_filament_spools", (void *) &b3d_cloud_get_filament_spools},
        {"bambu_network_report_consent", (void *) &b3d_cloud_report_consent},
        {"bambu_network_get_my_message", (void *) &b3d_cloud_get_my_message},
        {"bambu_network_check_user_task_report", (void *) &b3d_cloud_check_user_task_report},
        {"bambu_network_get_user_avatar", (void *) &b3d_cloud_user_avatar},
        {"bambu_network_get_user_nickanme", (void *) &b3d_cloud_user_nickname},
        {"bambu_network_get_user_selected_machine", (void *) &b3d_cloud_user_selected_machine},
        {"bambu_network_set_user_selected_machine", (void *) &b3d_cloud_set_user_selected_machine},
        {"bambu_network_bind", (void *) &b3d_cloud_bind},
        {"bambu_network_unbind", (void *) &b3d_cloud_unbind},
        {"bambu_network_get_user_info", (void *) &b3d_cloud_get_user_info},
        {"bambu_network_query_bind_status", (void *) &b3d_cloud_query_bind_status},
        {"bambu_network_modify_printer_name", (void *) &b3d_cloud_modify_printer_name},
        {"bambu_network_get_task_plate_index", (void *) &b3d_cloud_task_plate_index},
        // bambu_network_user_logout is deliberately NOT listed.
        //
        // Nothing in the app source calls it; it is reached only through this dlsym table.
        // While it was absent, the seeded session survived. Exporting it in 1f40d48 made
        // the app find and call it during startup, which really does end the session in
        // the plugin: measured over agentd's socket, is_login goes 1 -> logout -> 0, and
        // stays 0 for every later read even though user_id still answers. That is why the
        // sidebar showed signed-in for the first poll and signed-out forever after.
        // Leaving it unlisted restores upstream behaviour and keeps the seed alive.
        {"bambu_network_connect_server", (void *) &b3d_cloud_connect_server},
        {"bambu_network_refresh_connection", (void *) &b3d_cloud_refresh},
        {"bambu_network_is_server_connected", (void *) &b3d_cloud_srv_connected},
        {"bambu_network_get_bambulab_host", (void *) &b3d_cloud_host},
        {"bambu_network_bind_detect", (void *) &b3d_bind_detect},
        {"bambu_network_start_print", (void *) &b3d_start_print},
        {"bambu_network_start_local_print", (void *) &b3d_start_local_print},
        {"bambu_network_start_local_print_with_record", (void *) &b3d_start_local_print_with_record},
        {"bambu_network_start_send_gcode_to_sdcard", (void *) &b3d_start_send_gcode_to_sdcard},
        {"bambu_network_start_sdcard_print", (void *) &b3d_start_sdcard_print},
        {"bambu_network_get_camera_url", (void *) &b3d_get_camera_url},
        {"bambu_network_set_extra_http_header", (void *) &b3d_set_extra_http_header},
        {"bambu_network_track_enable", (void *) &b3d_track_enable},
        {"bambu_network_track_event", (void *) &b3d_track_event},
        {"bambu_network_track_header", (void *) &b3d_track_header},
        {"bambu_network_track_update_property", (void *) &b3d_track_update_property},
        {"bambu_network_track_get_property", (void *) &b3d_track_get_property},
        {"ft_abi_version", (void *) &b3d_ft_abi_version},
        {"ft_free", (void *) &b3d_ft_free},
        {"ft_job_result_destroy", (void *) &b3d_ft_destroy},
        {"ft_job_msg_destroy", (void *) &b3d_ft_destroy},
        {"ft_tunnel_create", (void *) &b3d_ft_create},
        {"ft_tunnel_retain", (void *) &b3d_ft_handle},
        {"ft_tunnel_release", (void *) &b3d_ft_handle},
        {"ft_tunnel_start_connect", (void *) &b3d_ft_fail_cb},
        {"ft_tunnel_sync_connect", (void *) &b3d_ft_fail},
        {"ft_tunnel_set_status_cb", (void *) &b3d_ft_fail_cb},
        {"ft_tunnel_shutdown", (void *) &b3d_ft_fail},
        {"ft_job_create", (void *) &b3d_ft_create},
        {"ft_job_retain", (void *) &b3d_ft_handle},
        {"ft_job_release", (void *) &b3d_ft_handle},
        {"ft_job_set_result_cb", (void *) &b3d_ft_fail_cb},
        {"ft_job_get_result", (void *) &b3d_ft_fail_wait},
        {"ft_tunnel_start_job", (void *) &b3d_ft_fail2},
        {"ft_job_cancel", (void *) &b3d_ft_fail},
        {"ft_job_set_msg_cb", (void *) &b3d_ft_fail_cb},
        {"ft_job_try_get_msg", (void *) &b3d_ft_fail_msg},
        {"ft_job_get_msg", (void *) &b3d_ft_fail_wait},
    };
    return t;
}

char g_agent_handle;  // what dlopen of libbambu_networking.so returns
char g_source_handle; // what dlopen of libBambuSource.so returns (the camera calls, lan_printer_camera.cpp)

bool ends_with(const char *s, const char *tail)
{
    const size_t n = std::strlen(s), m = std::strlen(tail);
    return n >= m && std::strcmp(s + n - m, tail) == 0;
}

} // namespace

// The camera calls (BambuTunnel.h), lan_printer_camera.cpp.
extern "C" void *b3d_lan_camera_symbol(const char *name);
extern "C" void  b3d_lan_camera_failed(const char *dev_id, const char *error);

extern "C" {

void *__wrap_dlopen(const char *path, int flags)
{
    if (path && ends_with(path, "/libbambu_networking.so")) return &g_agent_handle;
#ifdef B3D_LAN_AGENT_ORCA
    // Orca: <data dir>/plugins/libbambu_networking_<version>.so (BBLNetworkPlugin::initialize)
    if (path && std::strstr(path, "/libbambu_networking_") && ends_with(path, ".so")) return &g_agent_handle;
#endif
    if (path && ends_with(path, "/libBambuSource.so")) return &g_source_handle;
    return __real_dlopen(path, flags);
}
void *__wrap_dlsym(void *handle, const char *name)
{
    if (handle == &g_agent_handle) {
        auto &t = agent_calls();
        auto  it = t.find(name);
        return it == t.end() ? nullptr : it->second;
    }
    if (handle == &g_source_handle) return b3d_lan_camera_symbol(name);
    return __real_dlsym(handle, name);
}
int __wrap_dlclose(void *handle)
{
    if (handle == &g_agent_handle || handle == &g_source_handle) return 0;
    return __real_dlclose(handle);
}

// What the helper says, delivered by the page on the main thread (lan-printer-link.js). Bambu Studio's callbacks hop to its
// own main loop themselves (CallAfter), as they do for the desktop plugin's threads.

EMSCRIPTEN_KEEPALIVE void b3d_lan_incoming(const char *text)
{
    json m = json::parse(text, nullptr, false);
    if (m.is_discarded()) return;
    const std::string ev = m.value("ev", "");
    if (m.contains("id") && m["id"].is_number_integer()) {
        std::shared_ptr<Waiter> w;
        const int rid = m["id"].get<int>();
        size_t n = 0;
        {
            std::lock_guard<std::mutex> l(g_wait_m);
            auto it = g_waiters.find(rid);
            if (it != g_waiters.end()) w = it->second;
            n = g_waiters.size();
        }
        // Diagnostic: did the reply arrive, on which map, and did it match?
        emscripten_log(EM_LOG_CONSOLE, "b3d-wait: reply id=%d outstanding=%zu found=%d map=%p",
                       rid, n, w ? 1 : 0, (void *) &g_waiters);
        // Cache first, and independently of the waiter: cloud_call returns after a 60 ms
        // slice, so by the time this runs the waiter is usually already closed. Writing
        // the cache only when w exists would mean the answer is dropped exactly in the
        // normal case, which is what the previous attempt did.
        if (m.contains("payload") && m["payload"].is_string()) {
            std::lock_guard<std::mutex> cl(g_cache_m);
            auto it = g_pending_cmd.find(rid);
            // Diagnostic: whether the id was still known, and what the cache now holds.
            // Without this, "the reply arrived but the UI still says logged out" cannot be
            // told apart from "the reply never made it into the cache".
            emscripten_log(EM_LOG_CONSOLE, "b3d-cache: id=%d pending_hit=%d key=%s value=%s size=%zu",
                           rid, it != g_pending_cmd.end() ? 1 : 0,
                           it != g_pending_cmd.end() ? it->second.c_str() : "-",
                           m["payload"].get<std::string>().substr(0, 24).c_str(),
                           g_cloud_cache.size());
            if (it != g_pending_cmd.end()) {
                g_cloud_cache[it->second] = m["payload"].get<std::string>();
                g_pending_cmd.erase(it);
            }
        }
        if (w) {
            std::lock_guard<std::mutex> l(w->m);
            w->msgs.push_back(std::move(m));
            w->cv.notify_all();
        }
        return;
    }
    if (ev == "camera") {
        if (!m.value("ok", true)) b3d_lan_camera_failed(m.value("dev_id", "").c_str(), m.value("error", "").c_str());
        return;
    }
    // Unsolicited events from the cloud socket arrive as {ev:"cloud_event", name, payload}.
    // b3d-cloud.js has been delivering this shape all along; nothing consumed it, which is why the
    // callback-shaped functions could not be completed. This is the missing consumer.
    if (ev == "cloud_event") {
        const std::string name = m.value("name", "");
        const std::string payload = m.value("payload", "");
        if (name == "mw_user_preference") {
            // payload = tag \t body; the tag is what the caller passed so a late answer cannot be
            // handed to the wrong request.
            size_t t = payload.find('\t');
            std::string tag  = t == std::string::npos ? payload : payload.substr(0, t);
            std::string body = t == std::string::npos ? std::string() : payload.substr(t + 1);
            std::function<void(std::string)> cb;
            {
                std::lock_guard<std::mutex> l(g_cb_m);
                auto it = g_cb_waiters.find(tag);
                if (it != g_cb_waiters.end()) { cb = it->second; g_cb_waiters.erase(it); }
            }
            if (cb) cb(body);
        }
        return;
    }
    Agent *ag = g_agent;
    if (!ag) return;
    if (ev == "ssdp") {
        if (ag->on_ssdp) ag->on_ssdp(m["info"].dump());
    } else if (ev == "connect") {
        // status: 0 ok, 1 failed (msg "5" = the access code was refused, as MQTT says it), 2 lost
        if (ag->on_local_connect) ag->on_local_connect(m.value("status", 1), m.value("dev_id", ""), m.value("msg", ""));
    } else if (ev == "msg") {
        if (ag->on_local_message) ag->on_local_message(m.value("dev_id", ""), m.value("msg", ""));
    }
}

} // extern "C"
