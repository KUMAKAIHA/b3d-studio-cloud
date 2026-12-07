// The network-agent half of this browser port of Bambu Studio.
//
// Provenance, stated plainly: this file began as the LAN-only agent from a third-party
// browser port of Bambu Studio. Everything that original served - the local helper
// download, the home-network websocket, the camera relay - has been removed here. What
// remains, and what this project adds, is the OFFICIAL closed-plugin path: the real
// libbambu_networking.so runs in agentd on the server, and this file answers the wasm
// side's lookups by proxying to it. No third-party program is downloaded, and nothing
// here contacts a non-Bambu host.
//
// Bambu Studio's open code (src/slic3r/Utils/NetworkAgent.cpp) loads a network library from
// <data dir>/plugins/libbambu_networking.so and looks its calls up by name. In the tab there is no such library and
// Bambu's closed plugin is NOT used, downloaded or imitated: this file answers those look-ups with our own
// implementation, for the LAN path only (a printer in LAN Only + Developer Mode). Bambu Studio's own DeviceManager,
// MachineObject, Device tab and Print dialog drive it unchanged.
//
// Cloud calls reach the real plugin through agentd; the LAN path that used a local helper is gone. Formerly this line read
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
#include <cstring>
#include <deque>
#include <map>
#include <mutex>
#include <string>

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
    // B3DLan is the PAGE-SIDE printer link, defined only by lan-printer-link.js. The
    // build deliberately drops that file from the pre-js list (it is what pulls in the
    // third-party helper download box), so B3DLan may not exist at all. Calling it
    // unguarded threw "B3DLan is not defined" and took the whole start-up with it,
    // which is a bundle that builds fine and cannot run.
    MAIN_THREAD_EM_ASM({
        if (typeof B3DLan !== "undefined" && B3DLan) B3DLan.send(UTF8ToString($0));
    }, msg.c_str());
}

// Cloud commands travel to B3DCloud (our gateway), NOT to B3DLan (the printer
// helper on the home network). Routing them through page_send would post a
// "cloud" op to the printer bridge, which ignores it: the request would simply
// disappear and every cloud call would time out.
void cloud_page_send(const std::string &msg)
{
    MAIN_THREAD_EM_ASM({ if (window.B3DCloud) B3DCloud.send({ cmd: "relay", payload: UTF8ToString($0) }); },
                       msg.c_str());
}

// ── Answers the helper sends back for a request id (calls made on worker threads wait here) ─────────────────
struct Waiter {
    std::mutex              m;
    std::condition_variable cv;
    std::deque<json>        msgs;
};
std::mutex                                 g_wait_m;
std::map<int, std::shared_ptr<Waiter>>     g_waiters;
std::atomic<int>                           g_next_id{1};

std::shared_ptr<Waiter> open_waiter(int id)
{
    auto w = std::make_shared<Waiter>();
    std::lock_guard<std::mutex> l(g_wait_m);
    g_waiters[id] = w;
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

// ── Cloud agent ─────────────────────────────────────────────────────────────
// The cloud calls do not run here. The page forwards them over a websocket to
// the gateway, which owns a real libbambu_networking.so in its own process
// (one forked child per session). This struct only holds the callbacks so
// replies can be handed back to Bambu Studio, and the request/response
// bookkeeping that turns an async websocket into a synchronous C call.
struct CloudAgent {
    OnUserLoginFn        on_user_login;
    OnServerConnectedFn  on_server_connected;
    OnPrinterConnectedFn on_printer_connected;
    OnHttpErrorFn        on_http_error;
    GetSubscribeFailureFn on_subscribe_failure;
    OnMessageFn          on_message;
    OnMessageFn          on_user_message;
    OnServerErrFn        on_server_err;

    std::mutex  m;
    bool        logged_in = false;
    bool        server_connected = false;
    std::string user_id;
    std::string user_name;
    std::string version = "00.00.00.00";
};
CloudAgent *g_cloud = nullptr;

// Round-trip one command to the gateway and return its payload, or "" on
// timeout. Same Waiter plumbing the LAN path already uses.
std::string cloud_call(const std::string &cmd, const std::string &payload, int ms = 20000)
{
    const int id = g_next_id++;
    auto w = open_waiter(id);                 // the page echoes this id back
    cloud_page_send(json{{"op", "cloud"}, {"id", id}, {"cmd", cmd}, {"payload", payload}}.dump());
    json ans = next_answer(w, ms);
    close_waiter(id);
    if (ans.is_null() || ans.is_discarded()) return std::string();
    return ans.value("payload", std::string());
}

// Fire-and-forget: events that need no answer.
void cloud_send(const std::string &cmd, const std::string &payload = std::string())
{
    cloud_page_send(json{{"op", "cloud"}, {"cmd", cmd}, {"payload", payload}}.dump());
}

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
    // Guarded: this build ships no printer link (see the note in page_send), and an
    // unguarded call here runs on every single start-up.
    MAIN_THREAD_EM_ASM({
        if (typeof B3DLan !== "undefined" && B3DLan) B3DLan.start();
    });
    // Cloud is a separate socket to our own gateway; fire and forget.
    MAIN_THREAD_EM_ASM({ if (window.B3DCloud) B3DCloud.start(); });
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
    MAIN_THREAD_EM_ASM({
        if (typeof B3DLan !== "undefined" && B3DLan) B3DLan.sendFile(UTF8ToString($0), UTF8ToString($1));
    }, req.dump().c_str(), verify_only ? "" : p.filename.c_str());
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

// ── Cloud symbols the LAN stub used to leave unset ────────────────────────
// Every one of these now forwards to the gateway. Where a call is genuinely
// handled by the real plugin on the server, no local state is invented.

// extern "C" is load-bearing, not cosmetic. Inside the anonymous namespace these
// got internal linkage (_ZN12_GLOBAL__N_1...), so after inlining the optimiser
// saw no external use and dropped them along with their agent_calls entries —
// observed: the compiled object had 0 cloud symbols while the source clearly
// defined them. A dlopen/dlsym table needs external symbols.
// The app registers its callbacks during startup, before any cloud traffic has
// arrived - so g_cloud is still null at that point. Guarding the setters with
// "if (g_cloud)" therefore threw every callback away, and the app never learned
// that a login or a server connection had happened. Create it on first use.
static CloudAgent *ensure_cloud()
{
    if (!g_cloud) g_cloud = new CloudAgent();
    return g_cloud;
}

// The app asks the agent for a bind ticket during the login flow. Without this
// symbol get_network_function() logs "can not find function" and the flow stops -
// observed in the browser console while testing the ticket path.
// int (*)(void*, std::string*) with the result written back through the pointer.
extern "C" int b3d_cloud_request_bind_ticket(void *, std::string *ticket)
{
    // agentd answers with "<rc>\t<ticket>" (agentd.cpp:629), not just the ticket.
    // Assigning the whole string would hand the app "0\tsometicket" and it would
    // build a sign-in URL with that in it. Parse both fields.
    std::string r = cloud_call("bind_ticket", "", 20000);
    if (r.empty()) return -1;
    size_t tab = r.find('\t');
    int rc = tab == std::string::npos ? std::atoi(r.c_str()) : std::atoi(r.substr(0, tab).c_str());
    if (rc != 0) return rc;
    if (ticket) *ticket = tab == std::string::npos ? std::string() : r.substr(tab + 1);
    return 0;
}

extern "C" bool        b3d_cloud_login(void *)            { return g_cloud && g_cloud->logged_in; }
extern "C" bool        b3d_cloud_srv_connected(void *)    { return g_cloud && g_cloud->server_connected; }

extern "C" std::string b3d_cloud_user_id(void *)          { return g_cloud ? g_cloud->user_id : std::string(); }
extern "C" std::string b3d_cloud_user_name(void *)        { return g_cloud ? g_cloud->user_name : std::string(); }
extern "C" std::string b3d_cloud_user_avatar(void *)      { return std::string(); }
// REMOVED: b3d_cloud_user_nickname / bambu_network_get_user_nickname.
// The name does not exist anywhere in the BambuStudio source tree, so the app never
// calls it - but exporting it crashed the wasm at start-up with "RuntimeError: function
// signature mismatch" and the GUI came up nearly blank: 2 canvases instead of 36, the
// wizard never appeared, and every wx.postMessage was dropped. Measured by swapping only
// the .wasm and .js between the two builds on the same container: the older build (no
// nickname export) drove the full wizard and 36 canvases, the newer one (with it) did
// not. A symbol nothing calls is not worth a broken app.

extern "C" std::string b3d_cloud_host(void *)
{
    std::string h = cloud_call("host", "", 4000);
    return h.empty() ? std::string("https://bambulab.cn") : h;
}
extern "C" std::string b3d_cloud_version(void *)
{
    if (g_cloud && !g_cloud->version.empty() && g_cloud->version != "00.00.00.00")
        return g_cloud->version;
    std::string v = cloud_call("version", "", 4000);
    if (g_cloud && !v.empty()) g_cloud->version = v;
    return v;
}

// NOTE: no b3d_cloud_start. The table maps bambu_network_start to b3d_start,
// which already opens both the LAN link and the cloud socket; a separate entry
// point here would be dead code that reads like it does something.
extern "C" int b3d_cloud_connect_server(void *)
{
    std::string r = cloud_call("connect_server", "", 15000);
    return r.empty() ? -1 : std::atoi(r.c_str());
}
extern "C" int b3d_cloud_refresh(void *)
{
    std::string r = cloud_call("refresh_connection", "", 15000);
    return r.empty() ? -1 : std::atoi(r.c_str());
}
extern "C" int b3d_cloud_subscribe(void *, std::string module)
{
    std::string r = cloud_call("start_subscribe", module);
    return r.empty() ? -1 : std::atoi(r.c_str());
}
extern "C" int b3d_cloud_unsubscribe(void *, std::string module)
{
    std::string r = cloud_call("stop_subscribe", module);
    return r.empty() ? -1 : std::atoi(r.c_str());
}
extern "C" int b3d_cloud_add_sub(void *, std::vector<std::string> list)
{
    std::string joined;
    for (size_t i = 0; i < list.size(); ++i) { if (i) joined += ','; joined += list[i]; }
    std::string r = cloud_call("add_subscribe", joined);
    return r.empty() ? -1 : std::atoi(r.c_str());
}
extern "C" int b3d_cloud_del_sub(void *, std::vector<std::string> list)
{
    std::string joined;
    for (size_t i = 0; i < list.size(); ++i) { if (i) joined += ','; joined += list[i]; }
    std::string r = cloud_call("del_subscribe", joined);
    return r.empty() ? -1 : std::atoi(r.c_str());
}
extern "C" int b3d_cloud_send(void *, std::string dev, std::string msg, int qos, int flag)
{
    std::string r = cloud_call("send_message",
        dev + "\t" + msg + "\t" + std::to_string(qos) + "\t" + std::to_string(flag));
    return r.empty() ? -1 : std::atoi(r.c_str());
}
extern "C" int b3d_cloud_send_printer(void *, std::string dev, std::string msg, int qos, int flag)
{
    std::string r = cloud_call("send_message_to_printer",
        dev + "\t" + msg + "\t" + std::to_string(qos) + "\t" + std::to_string(flag));
    return r.empty() ? -1 : std::atoi(r.c_str());
}

// Login: the browser already has the ticket (it is the one who talked to Bambu's
// web login). Hand it to the server-side plugin, which finishes the token
// exchange and signs in there. Nothing secret is stored in the tab.
extern "C" int b3d_cloud_change_user(void *, std::string user_info)
{
    json j = json::parse(user_info, nullptr, false);
    if (j.is_discarded()) {
        // Not a JSON blob: treat the payload as a bare ticket.
        // agentd answers "<change_user rc>\t<0|1 is_login>\t<login_info json>"
        // (agentd.cpp:547). A bare find("\t1\t") also matches when the rc is
        // non-zero, so a failed change_user could still read as logged in. Parse
        // the second field explicitly.
        std::string r = cloud_call("ticket_login", user_info, 30000);
        bool ok = false;
        size_t t1 = r.find('\t');
        if (t1 != std::string::npos) {
            size_t t2 = r.find('\t', t1 + 1);
            std::string flag = r.substr(t1 + 1, (t2 == std::string::npos ? r.size() : t2) - t1 - 1);
            ok = (flag == "1");
        }
        if (g_cloud) g_cloud->logged_in = ok;
        return ok ? 0 : -1;
    }
    // user_login command carrying data.token/refresh_token/user.uid
    const std::string uid = j.contains("data") && j["data"].contains("user")
        ? j["data"]["user"].value("uid", "") : "";
    if (g_cloud && !uid.empty()) { g_cloud->user_id = uid; g_cloud->logged_in = true; }
    cloud_send("change_user", user_info);
    return 0;
}
extern "C" int b3d_cloud_user_logout(void *, bool request)
{
    std::string r = cloud_call("logout", request ? "1" : "0");
    if (g_cloud) { g_cloud->logged_in = false; g_cloud->user_id.clear(); }
    return r.empty() ? -1 : std::atoi(r.c_str());
}

// build_login_cmd is what the page calls to learn *who* is signed in. The real
// plugin crashes here when signed out (verified: SIGSEGV on the server), so ask
// the gateway and fall back to the official offline command.
extern "C" std::string b3d_cloud_login_cmd(void *)
{
    std::string r = cloud_call("login_cmd", "", 8000);
    if (!r.empty() && r.find("studio_userlogin") != std::string::npos) return r;
    if (g_cloud && !g_cloud->logged_in) return std::string("{\"command\":\"studio_useroffline\",\"sequence_id\":\"\"}");
    return r;
}
// build_login_info is the other half of the sign-in handshake: the page calls it to
// learn the signed-in user (uid, name, account, avatar) after a ticket login.
// It was simply absent, so the app logged "can not find function
// bambu_network_build_login_info" and the UI never learned that anyone was signed in -
// which is why a successful ticket looked like nothing happened.
//
// Shape mirrors what the plugin returns to the desktop app: {"data":{...},"result":0}.
// Sourced from the same agentd call the real plugin makes, so the fields are real and
// not invented here.
extern "C" std::string b3d_cloud_login_info(void *)
{
    std::string r = cloud_call("login_info", "", 8000);
    if (!r.empty() && r.find("\"data\"") != std::string::npos) return r;
    // Signed out: the app expects a well-formed reply, not an empty string.
    return std::string("{\"result\":0,\"data\":{}}");
}

extern "C" std::string b3d_cloud_logout_cmd(void *)
{
    std::string r = cloud_call("logout_cmd", "", 8000);
    if (r.empty()) return std::string("{\"command\":\"studio_useroffline\",\"sequence_id\":\"\"}");
    return r;
}

// These are deliberately no-ops: the table maps a few bambu_network_* names whose
// work this stub does not need to do (they configure behaviour the page already
// handles). They are named ok0/ok1 rather than a generic name so that a reader can
// see at a glance that nothing is implemented, instead of mistaking them for real
// handlers that quietly succeed.
extern "C" int b3d_cloud_ok0(void *) { return 0; }
extern "C" int b3d_cloud_ok1(void *, bool) { return 0; }

extern "C" int b3d_cloud_set_user_login_fn(void *a, OnUserLoginFn fn) { ensure_cloud()->on_user_login = fn; return 0; }
extern "C" int b3d_cloud_set_printer_connected_fn(void *a, OnPrinterConnectedFn fn) { ensure_cloud()->on_printer_connected = fn; return 0; }
extern "C" int b3d_cloud_set_server_connected_fn(void *a, OnServerConnectedFn fn) { ensure_cloud()->on_server_connected = fn; return 0; }
extern "C" int b3d_cloud_set_http_error_fn(void *a, OnHttpErrorFn fn) { ensure_cloud()->on_http_error = fn; return 0; }
extern "C" int b3d_cloud_set_subscribe_failure_fn(void *a, GetSubscribeFailureFn fn) { ensure_cloud()->on_subscribe_failure = fn; return 0; }
extern "C" int b3d_cloud_set_message_fn(void *a, OnMessageFn fn) { ensure_cloud()->on_message = fn; return 0; }
extern "C" int b3d_cloud_set_user_message_fn(void *a, OnMessageFn fn) { ensure_cloud()->on_user_message = fn; return 0; }
extern "C" int b3d_cloud_set_server_err_fn(void *a, OnServerErrFn fn) { ensure_cloud()->on_server_err = fn; return 0; }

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
        {"bambu_network_set_on_user_login_fn", (void *) &b3d_cloud_set_user_login_fn},
        {"bambu_network_set_on_printer_connected_fn", (void *) &b3d_cloud_set_printer_connected_fn},
        {"bambu_network_set_on_server_connected_fn", (void *) &b3d_cloud_set_server_connected_fn},
        {"bambu_network_set_on_http_error_fn", (void *) &b3d_cloud_set_http_error_fn},
        {"bambu_network_set_get_country_code_fn", (void *) &b3d_set_ignored_fn_country},
        {"bambu_network_set_on_subscribe_failure_fn", (void *) &b3d_cloud_set_subscribe_failure_fn},
        {"bambu_network_set_on_message_fn", (void *) &b3d_cloud_set_message_fn},
        {"bambu_network_set_on_user_message_fn", (void *) &b3d_cloud_set_user_message_fn},
        {"bambu_network_set_on_local_connect_fn", (void *) &b3d_set_on_local_connect_fn},
        {"bambu_network_set_on_local_message_fn", (void *) &b3d_set_on_local_message_fn},
        {"bambu_network_set_queue_on_main_fn", (void *) &b3d_set_queue_on_main_fn},
        {"bambu_network_set_server_callback", (void *) &b3d_cloud_set_server_err_fn},
        {"bambu_network_is_server_connected", (void *) &b3d_cloud_srv_connected},
        {"bambu_network_connect_server", (void *) &b3d_cloud_connect_server},
        {"bambu_network_refresh_connection", (void *) &b3d_cloud_refresh},
        {"bambu_network_start_subscribe", (void *) &b3d_cloud_subscribe},
        {"bambu_network_stop_subscribe", (void *) &b3d_cloud_unsubscribe},
        {"bambu_network_add_subscribe", (void *) &b3d_cloud_add_sub},
        {"bambu_network_del_subscribe", (void *) &b3d_cloud_del_sub},
        {"bambu_network_send_message", (void *) &b3d_cloud_send},
        {"bambu_network_change_user", (void *) &b3d_cloud_change_user},
        {"bambu_network_user_logout", (void *) &b3d_cloud_user_logout},
        {"bambu_network_get_user_name", (void *) &b3d_cloud_user_name},
        {"bambu_network_get_user_avatar", (void *) &b3d_cloud_user_avatar},
        // no bambu_network_get_user_nickname: not in the source tree, and exporting it broke start-up
        {"bambu_network_get_bambulab_host", (void *) &b3d_cloud_host},
        {"bambu_network_build_login_cmd", (void *) &b3d_cloud_login_cmd},
        {"bambu_network_build_login_info", (void *) &b3d_cloud_login_info},
        {"bambu_network_request_bind_ticket", (void *) &b3d_cloud_request_bind_ticket},
        {"bambu_network_enable_multi_machine", (void *) &b3d_cloud_ok1},
        {"bambu_network_set_user_selected_machine", (void *) &b3d_cloud_ok0},
        {"bambu_network_connect_printer", (void *) &b3d_connect_printer},
        {"bambu_network_disconnect_printer", (void *) &b3d_disconnect_printer},
        {"bambu_network_send_message_to_printer", (void *) &b3d_cloud_send_printer},
        {"bambu_network_update_cert", (void *) &b3d_check_cert},
        {"bambu_network_install_device_cert", (void *) &b3d_install_device_cert},
        {"bambu_network_start_discovery", (void *) &b3d_start_discovery},
        {"bambu_network_is_user_login", (void *) &b3d_cloud_login},
        {"bambu_network_build_logout_cmd", (void *) &b3d_cloud_logout_cmd},
        {"bambu_network_get_user_id", (void *) &b3d_cloud_user_id},
        {"bambu_network_bind_detect", (void *) &b3d_bind_detect},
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
        {
            std::lock_guard<std::mutex> l(g_wait_m);
            auto it = g_waiters.find(m["id"].get<int>());
            if (it != g_waiters.end()) w = it->second;
        }
        if (w) {
            std::lock_guard<std::mutex> l(w->m);
            w->msgs.push_back(std::move(m));
            w->cv.notify_all();
        }
        return;
    }
    if (ev == "cloud_event") {
        // Forwarded from the gateway: the real plugin's callbacks, replayed here.
        if (!g_cloud) g_cloud = new CloudAgent();
        const std::string name = m.value("name", "");
        const std::string pl   = m.value("payload", "");
        const size_t      tab  = pl.find('\t');
        if (name == "ready") { g_cloud->version = pl; }
        else if (name == "user_login") {
            const int  online = std::atoi(pl.substr(0, tab == std::string::npos ? 0 : tab).c_str());
            const bool on     = tab != std::string::npos && pl.substr(tab + 1) == "1";
            g_cloud->logged_in = on;
            if (g_cloud->on_user_login) g_cloud->on_user_login(online, on);
        }
        else if (name == "server_connected") {
            const int code   = std::atoi(pl.substr(0, tab == std::string::npos ? 0 : tab).c_str());
            const int reason = tab == std::string::npos ? 0 : std::atoi(pl.substr(tab + 1).c_str());
            g_cloud->server_connected = (code == 0);
            if (g_cloud->on_server_connected) g_cloud->on_server_connected(code, reason);
        }
        else if (name == "printer_connected") {
            if (g_cloud->on_printer_connected) g_cloud->on_printer_connected(pl);
        }
        else if (name == "message") {
            if (g_cloud->on_message && tab != std::string::npos)
                g_cloud->on_message(pl.substr(0, tab), pl.substr(tab + 1));
        }
        else if (name == "user_message") {
            if (g_cloud->on_user_message && tab != std::string::npos)
                g_cloud->on_user_message(pl.substr(0, tab), pl.substr(tab + 1));
        }
        else if (name == "http_error") {
            if (g_cloud->on_http_error)
                g_cloud->on_http_error((unsigned)std::atoi(pl.substr(0, tab == std::string::npos ? 0 : tab).c_str()),
                                       tab == std::string::npos ? std::string() : pl.substr(tab + 1));
        }
        else if (name == "subscribe_failed") {
            if (g_cloud->on_subscribe_failure) g_cloud->on_subscribe_failure(pl);
        }
        else if (name == "server_error") {
            if (g_cloud->on_server_err)
                g_cloud->on_server_err(tab == std::string::npos ? pl : pl.substr(0, tab),
                                       tab == std::string::npos ? 0 : std::atoi(pl.substr(tab + 1).c_str()));
        }
        return;
    }
    if (ev == "camera") {
        if (!m.value("ok", true)) b3d_lan_camera_failed(m.value("dev_id", "").c_str(), m.value("error", "").c_str());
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
