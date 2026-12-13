// agentd — owns the REAL closed-source Bambu network plugin.
//
// Model:
//   parent  : listens on a unix socket, accepts, forks one child per connection
//   child   : dlopen(libbambu_networking.so), create_agent(), then relays the
//             line protocol to that agent
//
// Why fork: create_agent() is a process-wide singleton (verified: 3 calls return
// the same pointer). fork() is the only cheap way to give every end user an
// independent agent, and copy-on-write means the 64 MB of plugin text is shared.
// Measured: +2.6 MB RSS per child.

#include <dlfcn.h>
#include <unistd.h>
#include <dirent.h>
#include <signal.h>
#include <pthread.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <sys/wait.h>
#include <sys/stat.h>
#include <sys/resource.h>
#include <sys/time.h>
#include <fcntl.h>
#include <errno.h>
#include <poll.h>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <cstdarg>
#include <string>
#include <vector>
#include <map>
#include <mutex>
#include <condition_variable>
#include <deque>
#include <functional>
#include <thread>
#include <atomic>
#include <chrono>

#include "slic3r/Utils/bambu_networking.hpp"
#include "proto.h"
#include <nlohmann/json.hpp>

using namespace BBL;

// ───────────────────────────── logging ──────────────────────────────────────
static int g_log_fd = -1;
static void logf_(const char* fmt, ...) {
    char buf[2048];
    va_list ap; va_start(ap, fmt);
    int n = vsnprintf(buf, sizeof buf, fmt, ap);
    va_end(ap);
    if (n < 0) return;
    if (g_log_fd >= 0) { ssize_t w = write(g_log_fd, buf, (size_t)n); (void)w; }
    else { ssize_t w = write(2, buf, (size_t)n); (void)w; }
}
#define LOG(...) do { logf_("[agentd pid=%d] ", (int)getpid()); logf_(__VA_ARGS__); logf_("\n"); } while (0)

// ───────────────────────────── plugin ABI ───────────────────────────────────
typedef std::string (*FnGetVersion)(void);
typedef void*       (*FnCreateAgent)(std::string);
typedef int         (*FnDestroyAgent)(void*);
typedef int         (*FnAgent)(void*);
typedef int         (*FnAgentStr)(void*, std::string);
typedef int         (*FnAgentStr2)(void*, std::string, std::string);
typedef bool        (*FnIsUserLogin)(void*);
typedef std::string (*FnRetStr)(void*);
typedef int         (*FnChangeUser)(void*, std::string);
typedef int         (*FnUserLogout)(void*, bool);
typedef bool        (*FnIsServerConnected)(void*);
typedef int         (*FnConnectServer)(void*);
typedef int         (*FnRefreshConnection)(void*);
typedef int         (*FnStartSubscribe)(void*, std::string);
typedef int         (*FnStopSubscribe)(void*, std::string);
typedef int         (*FnVecStr)(void*, std::vector<std::string>);
typedef int         (*FnSendMessage)(void*, std::string, std::string, int, int);
typedef int         (*FnConnectPrinter)(void*, std::string, std::string, std::string, std::string, bool);
typedef bool        (*FnStartDiscovery)(void*, bool, bool);
typedef void        (*FnEnableMultiMachine)(void*, bool);
typedef int         (*FnSetUserSelectedMachine)(void*, std::string);
typedef int         (*FnPingBind)(void*, std::string);
typedef int         (*FnBindDetect)(void*, std::string, std::string, detectResult&);
typedef int         (*FnGetUserPrintInfo)(void*, unsigned*, std::string*);
typedef int         (*FnGetUserTasks)(void*, TaskQueryParams, std::string*);
typedef int         (*FnGetTaskPlateIndex)(void*, std::string, int*);
typedef int         (*FnGetSubtaskInfo)(void*, std::string, std::string*, unsigned*, std::string*);
typedef int         (*FnGetSubtaskInfo3)(void*, std::string, int*, bool*);
typedef int         (*FnQueryBindStatus)(void*, std::vector<std::string>, unsigned*, std::string*);
// Both signatures taken from NetworkAgent.hpp, which is the authoritative ABI header (110
// typedefs there): func_unbind at :61, func_get_user_info at :103.
// func_bind needs an OnUpdateStatusFn. agentd has no status-callback plumbing at all (0 uses),
// and the local print path does not need one either, so it is passed as nullptr. If the plugin
// rejects a null callback this returns an error code and the caller sees it - which is a better
// outcome than inventing a callback that cannot report anywhere.
// NetworkAgent.hpp:51-52 and :63. Note the spelling of "nickanme" is the app's own - it is
// spelled that way in the header, so the dlsym name must match that misspelling or the lookup
// can never succeed.
// get_user_avatar already exists as FnRetStr (line 70), which is the same std::string(void*)
// signature - so it is only the other two that need declaring here.
typedef std::string (*FnGetUserNickanme)(void*);
// NetworkAgent.hpp:58, :80, :81. The token/profile pair (:117/:118) is deliberately not bound -
// both need a ticket as input and the seed's credential is expired, so they could not be verified.
typedef int         (*FnReportConsent)(void*, std::string);
// NetworkAgent.hpp:85, :88, :96 - the param structs live in bambu_networking.hpp (:315, :335, :389)
// and are small enough to send as tab-separated fields.
typedef int         (*FnGetPrintQueueProjects)(void*, PrintQueueProjectsQueryParams, std::string*);
typedef int         (*FnDeletePrintQueueProject)(void*, PrintQueueProjectDeleteParams, std::string*);
typedef int         (*FnGetFilamentSpools)(void*, FilamentQueryParams, std::string*);
// NetworkAgent.hpp:101 - same shape as query_bind_status, no callback.
typedef int         (*FnGetPrinterFirmware)(void*, std::string, unsigned*, std::string*);
// NetworkAgent.hpp:115 - one out-string, no callback. The other remaining names are not this
// simple: put_setting takes a std::map*, get_setting_list and get_design_staffpick take callbacks,
// get_oss_config takes two reference out-parameters.
typedef int         (*FnGetModelMallHomeUrl)(void*, std::string*);
// NetworkAgent.hpp:78 and :100 - neither takes a callback.
typedef std::string (*FnGetStudioInfoUrl)(void*);
typedef int         (*FnGetFilamentConfig)(void*, std::string*);
// NetworkAgent.hpp:120 (no arguments), :141 (body out), :105 (subtask).
typedef int         (*FnTrackRemoveFiles)(void*);
typedef int         (*FnGetChildRegistrationKey)(void*, std::string*);
// FnGetSubtaskInfo is already declared at line 89; not repeated here.
// NetworkAgent.hpp:109 (url out), :121 (ticket out), and the delete/detail pair. All take zero or
// one string input, so none need the credential to be exercised at the binding level.
// NetworkAgent.hpp:89-94 - the print-queue plate variants. Their param structs are int64 and string
// only, so they marshal like the project variants that are already wired.
// NetworkAgent.hpp:86-87, :93, :95. All four take a struct of int64/string only. The create call
// (:84) is excluded because PrintQueueProjectCreateParams carries a std::vector of plates.
// NetworkAgent.hpp:72, the only bound call whose out-parameter is a nested map.
//
// It blocks indefinitely when the credential is expired (measured: still running at 85 s), and its
// caller is GUI_App::reload_settings at startup. So it is run through crash_isolated, which already
// gives us a child process with an 800 ms read deadline and a SIGKILL after it - exactly the bound
// this call needs. With no live session the reply is "{}" within a second and reload_settings treats
// it as "no cloud presets", which is the correct degradation rather than a stall.
// NetworkAgent.hpp:98, :99, :108. String in / string out only - no callbacks, no containers.
// NetworkAgent.hpp:127 - reference output parameters rather than pointers. At the ABI level a
// std::string& is a pointer, so the call works; the risk is getting their order wrong, which is why
// the wire format below names each field position explicitly.
typedef int         (*FnGetOssConfig)(void*, std::string&, std::string, unsigned&, std::string&);
// NetworkAgent.hpp:128-129. Four reference parameters in a row, which is the most order-sensitive
// signature bound so far: config& and pic_oss_path& are both strings that write back, so a swap shows
// up as plausible data in the wrong field rather than as an error. Reported positionally so the
// measurement can tell.
// NetworkAgent.hpp:136. SlotMappingItem is six flat fields, so a list of them encodes as a repeating
// group: amsSn|slotId|spoolId|rfid|amsId|amsType, items separated by ';'. The sibling
// sync_ams_filaments is NOT bound - AmsSyncItem has 17 fields including a nested
// std::vector<std::string> colors, which would need a two-level encoding that cannot be verified.
// NetworkAgent.hpp:132 - the first callback-shaped function actually bound. The reply to the caller is
// immediate ("accepted"); the plugin's callback fires later and is delivered as an event named
// "mw_user_preference", which the async path (proved by event_probe) carries to the page.
//
// The callback captures the id of the request that started it, so a late answer from a previous call
// cannot be mistaken for the current one.
typedef int         (*FnGetMwUserPreference)(void*, std::function<void(std::string)>);
typedef int         (*FnSyncSlotMappings)(void*, SlotMappingsSyncParams, std::string*);
typedef int         (*FnPutRatingPictureOss)(void*, std::string&, std::string&, std::string,
                                             int, unsigned&, std::string&);
typedef int         (*FnCreateFilamentSpool)(void*, std::string, std::string*);
typedef int         (*FnUpdateFilamentSpool)(void*, std::string, std::string, std::string*);
typedef int         (*FnGetSliceInfo)(void*, std::string, std::string, int, std::string*);
typedef int         (*FnGetUserPresets)(void*, std::map<std::string, std::map<std::string, std::string>>*);
typedef int         (*FnUpdatePrintQueueProject)(void*, PrintQueueProjectUpdateParams, std::string*);
typedef int         (*FnSortPrintQueueProject)(void*, PrintQueueProjectSortParams, std::string*);
typedef int         (*FnDeleteUnavailablePlates)(void*, PrintQueueUnavailablePlatesDeleteParams, std::string*);
typedef int         (*FnDownloadPrintQueueConfig)(void*, PrintQueueConfigDownloadParams, std::string*);
typedef int         (*FnUpdatePrintQueuePlate)(void*, PrintQueuePlateUpdateParams, std::string*);
typedef int         (*FnSortPrintQueuePlate)(void*, PrintQueuePlateSortParams, std::string*);
typedef int         (*FnDeletePrintQueuePlate)(void*, PrintQueuePlateDeleteParams, std::string*);
typedef int         (*FnExtractPrintQueuePlate)(void*, PrintQueuePlateExtractParams, std::string*);
typedef int         (*FnGetPrintQueueModelProfile)(void*, PrintQueueModelProfileQueryParams, std::string*);
typedef int         (*FnGetModelPublishUrl)(void*, std::string*);
typedef int         (*FnRequestBindTicket)(void*, std::string*);
typedef int         (*FnDeleteSetting)(void*, std::string);
typedef int         (*FnGetModelMallDetailUrl)(void*, std::string*, std::string);
typedef int         (*FnGetSoftMatchPending)(void*, SoftMatchPendingParams, std::string*);
typedef int         (*FnPostDeviceRegion)(void*, DeviceRegionParams, std::string*);
typedef int         (*FnGetMyMessage)(void*, int, int, int, unsigned*, std::string*);
typedef int         (*FnCheckUserTaskReport)(void*, int*, bool*);
typedef std::string (*FnGetUserSelectedMachine)(void*);
typedef int         (*FnBind)(void*, std::string, std::string, std::string, std::string,
                              std::string, bool, OnUpdateStatusFn);
typedef int         (*FnUnbind)(void*, std::string);
typedef int         (*FnGetUserInfo)(void*, int*);
typedef int         (*FnModifyPrinterName)(void*, std::string, std::string);
typedef int         (*FnGetCameraUrl)(void*, std::string, std::function<void(std::string)>);
typedef void        (*FnInstallDeviceCert)(void*, std::string, bool);
typedef int         (*FnSetExtraHttpHeader)(void*, std::map<std::string, std::string>);
typedef int         (*FnGetMyToken)(void*, std::string, unsigned*, std::string*);
typedef int         (*FnGetMyProfile)(void*, std::string, unsigned*, std::string*);

struct AgentApi {
    FnGetVersion              get_version = nullptr;
    FnCreateAgent             create_agent = nullptr;
    FnDestroyAgent            destroy_agent = nullptr;
    FnAgent                   init_log = nullptr;
    FnAgentStr                set_config_dir = nullptr;
    FnAgentStr2               set_cert_file = nullptr;
    FnAgentStr                set_country_code = nullptr;
    FnAgent                   start = nullptr;
    FnIsUserLogin             is_user_login = nullptr;
    FnRetStr                  build_login_cmd = nullptr;
    FnRetStr                  build_logout_cmd = nullptr;
    FnRetStr                  get_user_id = nullptr;
    FnRetStr                  get_user_name = nullptr;
    FnRetStr                  get_user_avatar = nullptr;
    FnRetStr                  get_user_nickname = nullptr;
    FnRetStr                  get_bambulab_host = nullptr;
    FnChangeUser              change_user = nullptr;
    FnUserLogout              user_logout = nullptr;
    FnIsServerConnected       is_server_connected = nullptr;
    FnConnectServer           connect_server = nullptr;
    FnRefreshConnection       refresh_connection = nullptr;
    FnStartSubscribe          start_subscribe = nullptr;
    FnStopSubscribe           stop_subscribe = nullptr;
    FnVecStr                  add_subscribe = nullptr;
    FnVecStr                  del_subscribe = nullptr;
    FnSendMessage             send_message = nullptr;
    FnSendMessage             send_message_to_printer = nullptr;
    FnConnectPrinter          connect_printer = nullptr;
    FnAgent                   disconnect_printer = nullptr;
    FnStartDiscovery          start_discovery = nullptr;
    FnEnableMultiMachine      enable_multi_machine = nullptr;
    FnSetUserSelectedMachine  set_user_selected_machine = nullptr;
    FnPingBind                ping_bind = nullptr;
    FnBindDetect              bind_detect = nullptr;
    FnGetUserPrintInfo        get_user_print_info = nullptr;
    FnGetUserTasks            get_user_tasks = nullptr;
    FnGetTaskPlateIndex       get_task_plate_index = nullptr;
    FnQueryBindStatus         query_bind_status = nullptr;
    FnGetUserNickanme         get_user_nickanme = nullptr;
    FnReportConsent           report_consent = nullptr;
    FnGetPrintQueueProjects   get_print_queue_projects = nullptr;
    FnDeletePrintQueueProject delete_print_queue_project = nullptr;
    FnGetFilamentSpools       get_filament_spools = nullptr;
    FnGetPrinterFirmware      get_printer_firmware = nullptr;
    FnGetModelMallHomeUrl     get_model_mall_home_url = nullptr;
    FnGetStudioInfoUrl        get_studio_info_url = nullptr;
    FnGetFilamentConfig       get_filament_config = nullptr;
    FnTrackRemoveFiles        track_remove_files = nullptr;
    FnGetChildRegistrationKey get_child_registration_key = nullptr;
    FnGetSubtaskInfo          get_subtask_info = nullptr;
    FnGetOssConfig            get_oss_config = nullptr;
    FnGetMwUserPreference     get_mw_user_preference = nullptr;
    FnSyncSlotMappings        sync_slot_mappings = nullptr;
    FnPutRatingPictureOss     put_rating_picture_oss = nullptr;
    FnCreateFilamentSpool     create_filament_spool = nullptr;
    FnUpdateFilamentSpool     update_filament_spool = nullptr;
    FnGetSliceInfo            get_slice_info = nullptr;
    FnGetUserPresets          get_user_presets = nullptr;
    FnUpdatePrintQueueProject update_print_queue_project = nullptr;
    FnSortPrintQueueProject   sort_print_queue_project = nullptr;
    FnDeleteUnavailablePlates delete_unavailable_print_queue_plates = nullptr;
    FnDownloadPrintQueueConfig download_print_queue_config = nullptr;
    FnUpdatePrintQueuePlate   update_print_queue_plate = nullptr;
    FnSortPrintQueuePlate     sort_print_queue_plate = nullptr;
    FnDeletePrintQueuePlate   delete_print_queue_plate = nullptr;
    FnExtractPrintQueuePlate  extract_print_queue_plate = nullptr;
    FnGetPrintQueueModelProfile get_print_queue_model_profile = nullptr;
    FnGetModelPublishUrl      get_model_publish_url = nullptr;
    FnRequestBindTicket       request_bind_ticket = nullptr;
    FnDeleteSetting           delete_setting = nullptr;
    FnGetModelMallDetailUrl   get_model_mall_detail_url = nullptr;
    FnGetSoftMatchPending     get_soft_match_pending = nullptr;
    FnPostDeviceRegion        post_device_region = nullptr;
    FnGetMyMessage            get_my_message = nullptr;
    FnCheckUserTaskReport     check_user_task_report = nullptr;
    FnGetUserSelectedMachine  get_user_selected_machine = nullptr;
    FnBind                    bind = nullptr;
    FnUnbind                  unbind = nullptr;
    FnGetUserInfo             get_user_info = nullptr;
    FnModifyPrinterName       modify_printer_name = nullptr;
    FnGetCameraUrl            get_camera_url = nullptr;
    FnInstallDeviceCert       install_device_cert = nullptr;
    FnSetExtraHttpHeader      set_extra_http_header = nullptr;
    FnGetMyToken              get_my_token = nullptr;
    FnGetMyProfile            get_my_profile = nullptr;
    // The plugin answers "who is signed in" itself. A seeded session (one started
    // from a signed-in config directory) has no ticket, so g_login_info stays empty -
    // but the plugin does know the account. Ask it rather than reconstructing.
    FnRetStr                  build_login_info = nullptr;

    // callback setters
    int (*set_on_ssdp_msg_fn)(void*, OnMsgArrivedFn) = nullptr;
    int (*set_on_user_login_fn)(void*, OnUserLoginFn) = nullptr;
    int (*set_on_printer_connected_fn)(void*, OnPrinterConnectedFn) = nullptr;
    int (*set_on_server_connected_fn)(void*, OnServerConnectedFn) = nullptr;
    int (*set_on_http_error_fn)(void*, OnHttpErrorFn) = nullptr;
    int (*set_get_country_code_fn)(void*, GetCountryCodeFn) = nullptr;
    int (*set_on_subscribe_failure_fn)(void*, GetSubscribeFailureFn) = nullptr;
    int (*set_on_message_fn)(void*, OnMessageFn) = nullptr;
    int (*set_on_user_message_fn)(void*, OnMessageFn) = nullptr;
    int (*set_on_local_connect_fn)(void*, OnLocalConnectedFn) = nullptr;
    int (*set_on_local_message_fn)(void*, OnMessageFn) = nullptr;
    int (*set_queue_on_main_fn)(void*, QueueOnMainFn) = nullptr;
    int (*set_server_callback)(void*, OnServerErrFn) = nullptr;
};

#define BIND(field, sym) api.field = (decltype(api.field))dlsym(h, sym)

// ───────────────────────────── child session ────────────────────────────────
namespace {

int g_sock = -1;
// How long a session may sit with no request before its child exits. The panel
// reconnects on demand, so a short timeout costs nothing and bounds memory.
static const int kIdleTimeoutMs = 120000;
static int g_idle_ms = 0;
std::mutex g_wr_m;
std::string g_country = "CN";
std::string g_slicer_uuid;
// Profile captured by a successful ticket login. The page asks for it through
// bambu_network_build_login_info; keeping it here means the answer is the account that
// actually signed in, not a second guess at it. Empty until then.
std::string g_login_info;

// ── main-thread pump ────────────────────────────────────────────────────────
// wxWidgets gives the plugin a real GUI loop through set_queue_on_main_fn.
// Running those callbacks inline executes them on whichever plugin thread
// queued them, which is not what the plugin expects. This is that loop.
struct MainLoop {
    std::mutex m;
    std::condition_variable cv;
    std::deque<std::function<void()>> q;
    std::thread th;
    std::atomic<bool> stop{false};

    void start() {
        th = std::thread([this] {
            for (;;) {
                std::function<void()> fn;
                {
                    std::unique_lock<std::mutex> lk(m);
                    cv.wait(lk, [this] { return stop.load() || !q.empty(); });
                    if (stop.load() && q.empty()) return;
                    fn = std::move(q.front());
                    q.pop_front();
                }
                if (fn) fn();
            }
        });
    }
    void post(std::function<void()> fn) {
        { std::lock_guard<std::mutex> lk(m); q.push_back(std::move(fn)); }
        cv.notify_one();
    }
    void shutdown() {
        stop.store(true);
        cv.notify_all();
        if (th.joinable()) th.join();
    }
};
MainLoop g_main;

// Stable per-session device id (the slicer sends app_config's slicer_uuid here).
std::string make_uuid() {
    unsigned char b[16];
    FILE* f = fopen("/dev/urandom", "rb");
    if (f) { size_t r = fread(b, 1, 16, f); (void)r; fclose(f); }
    else for (int i = 0; i < 16; ++i) b[i] = (unsigned char)(rand() & 0xff);
    b[6] = (unsigned char)((b[6] & 0x0f) | 0x40);
    b[8] = (unsigned char)((b[8] & 0x3f) | 0x80);
    char out[40];
    snprintf(out, sizeof out,
        "%02x%02x%02x%02x-%02x%02x-%02x%02x-%02x%02x-%02x%02x%02x%02x%02x%02x",
        b[0],b[1],b[2],b[3],b[4],b[5],b[6],b[7],b[8],b[9],b[10],b[11],b[12],b[13],b[14],b[15]);
    return std::string(out);
}

void send_raw(const std::string& line) {
    std::lock_guard<std::mutex> lk(g_wr_m);
    const char* p = line.data(); size_t left = line.size();
    while (left) {
        ssize_t n = write(g_sock, p, left);
        if (n <= 0) return;
        p += n; left -= (size_t)n;
    }
}
// The wire protocol is one record per line, tab separated. Anything the plugin
// hands us can contain a newline - printer MQTT payloads are JSON that is sometimes
// pretty-printed - and an unescaped newline would split one record into two, so
// every following record would be parsed misaligned. Escape before sending.
static std::string wire(const std::string& s) {
    std::string o;
    o.reserve(s.size() + 8);
    for (char c : s) {
        switch (c) {
            case '\n': o += "\\n"; break;
            case '\r': o += "\\r"; break;
            case '\t': o += "\\t"; break;
            default:   o += c;
        }
    }
    return o;
}
void send_ok(const std::string& id, const std::string& payload) { send_raw(id + "\tok\t" + wire(payload) + "\n"); }
void send_err(const std::string& id, const std::string& msg)   { send_raw(id + "\terr\t" + wire(msg) + "\n"); }
void send_event(const std::string& name, const std::string& payload) { send_raw("-\t" + wire(name) + "\t" + wire(payload) + "\n"); }

// The plugin segfaults inside build_login_cmd() when nobody is signed in (verified:
// rc=139 right after the host query). Run it in a throwaway child so a crash costs
// us one request instead of the whole session.
// Deadline-bounded sibling of crash_isolated, for calls that reach the network.
// crash_isolated stops reading after 800 ms of silence, which contains a crash but does not cap total
// time: a plugin call that keeps producing bytes holds the read loop open indefinitely.
// Measured through the full chain against the live deployment, three calls each:
//   ping_bind    1361 / 1279 / 1361 ms  steady, not a cold-start artefact
//   query_bind   3354 / 2313 /  258 ms  first calls round-trip, later cached
template <typename Fn>
std::string crash_isolated_ms(Fn fn, bool* ok, int budget_ms) {
    int pfd[2];
    if (pipe(pfd) != 0) { if (ok) *ok = false; return {}; }
    pid_t p = fork();
    if (p == 0) {
        close(pfd[0]);
        std::string s = fn();
        ssize_t w = write(pfd[1], s.data(), s.size());
        (void)w;
        close(pfd[1]);
        _exit(0);
    }
    close(pfd[1]);
    std::string out;
    char buf[4096];
    auto start = std::chrono::steady_clock::now();
    for (;;) {
        long long spent = (long long)std::chrono::duration_cast<std::chrono::milliseconds>(
            std::chrono::steady_clock::now() - start).count();
        if (spent >= budget_ms) break;
        struct pollfd pf{ pfd[0], POLLIN, 0 };
        int pr = poll(&pf, 1, 400);
        if (pr <= 0) continue;
        ssize_t n = read(pfd[0], buf, sizeof buf);
        if (n <= 0) break;
        out.append(buf, (size_t)n);
    }
    close(pfd[0]);
    int st = 0;
    pid_t w = waitpid(p, &st, WNOHANG);
    if (w == 0) { kill(p, SIGKILL); waitpid(p, &st, 0); }
    if (ok) *ok = WIFEXITED(st) && WEXITSTATUS(st) == 0;
    return out;
}

template <typename Fn>
std::string crash_isolated(Fn fn, bool* ok) {
    int pfd[2];
    if (pipe(pfd) != 0) { if (ok) *ok = false; return {}; }
    pid_t p = fork();
    if (p == 0) {
        close(pfd[0]);
        std::string s = fn();
        ssize_t w = write(pfd[1], s.data(), s.size());
        (void)w;
        close(pfd[1]);
        _exit(0);
    }
    close(pfd[1]);
    // The plugin is multi-threaded; fork() duplicates only the calling thread, but the
    // other threads' descriptors still exist in the child briefly. Read with a deadline
    // so a crash cannot hang us waiting for an EOF that never comes.
    std::string out;
    char buf[4096];
    for (;;) {
        struct pollfd pf{ pfd[0], POLLIN, 0 };
        int pr = poll(&pf, 1, 800);
        if (pr <= 0) break;                       // timeout or error: stop reading
        ssize_t n = read(pfd[0], buf, sizeof buf);
        if (n <= 0) break;
        out.append(buf, (size_t)n);
    }
    close(pfd[0]);
    int st = 0;
    pid_t w = waitpid(p, &st, WNOHANG);
    if (w == 0) { kill(p, SIGKILL); waitpid(p, &st, 0); }
    bool crashed = !WIFEXITED(st) || WEXITSTATUS(st) != 0;
    if (ok) *ok = !crashed;
    return out;
}

}  // namespace

int run_session(int fd, const std::string& so_path, const std::string& cfg_dir) {
    g_sock = fd;
    if (g_slicer_uuid.empty()) g_slicer_uuid = make_uuid();
    g_main.start();

    void* h = dlopen(so_path.c_str(), RTLD_LAZY | RTLD_LOCAL);
    if (!h) { send_event("fatal", std::string("dlopen: ") + dlerror()); return 1; }

    AgentApi api;
    BIND(get_version,             "bambu_network_get_version");
    BIND(create_agent,            "bambu_network_create_agent");
    BIND(destroy_agent,           "bambu_network_destroy_agent");
    BIND(init_log,                "bambu_network_init_log");
    BIND(set_config_dir,          "bambu_network_set_config_dir");
    BIND(set_cert_file,           "bambu_network_set_cert_file");
    BIND(set_country_code,        "bambu_network_set_country_code");
    BIND(start,                   "bambu_network_start");
    BIND(is_user_login,           "bambu_network_is_user_login");
    BIND(build_login_cmd,         "bambu_network_build_login_cmd");
    BIND(build_logout_cmd,        "bambu_network_build_logout_cmd");
    BIND(get_user_id,             "bambu_network_get_user_id");
    BIND(get_user_name,           "bambu_network_get_user_name");
    BIND(get_bambulab_host,       "bambu_network_get_bambulab_host");
    BIND(change_user,             "bambu_network_change_user");
    BIND(user_logout,             "bambu_network_user_logout");
    BIND(is_server_connected,     "bambu_network_is_server_connected");
    BIND(connect_server,          "bambu_network_connect_server");
    BIND(refresh_connection,      "bambu_network_refresh_connection");
    BIND(start_subscribe,         "bambu_network_start_subscribe");
    BIND(stop_subscribe,          "bambu_network_stop_subscribe");
    BIND(add_subscribe,           "bambu_network_add_subscribe");
    BIND(del_subscribe,           "bambu_network_del_subscribe");
    BIND(send_message,            "bambu_network_send_message");
    BIND(send_message_to_printer, "bambu_network_send_message_to_printer");
    BIND(connect_printer,         "bambu_network_connect_printer");
    BIND(disconnect_printer,      "bambu_network_disconnect_printer");
    BIND(start_discovery,         "bambu_network_start_discovery");
    BIND(enable_multi_machine,    "bambu_network_enable_multi_machine");
    BIND(set_user_selected_machine,"bambu_network_set_user_selected_machine");
    BIND(ping_bind,               "bambu_network_ping_bind");
    BIND(bind_detect,             "bambu_network_bind_detect");
    BIND(get_user_print_info,     "bambu_network_get_user_print_info");
    BIND(get_user_tasks,          "bambu_network_get_user_tasks");
    BIND(get_task_plate_index,    "bambu_network_get_task_plate_index");
    BIND(query_bind_status,       "bambu_network_query_bind_status");
    BIND(get_user_avatar,           "bambu_network_get_user_avatar");
    BIND(get_user_nickanme,         "bambu_network_get_user_nickanme");
    BIND(report_consent,            "bambu_network_report_consent");
    BIND(get_print_queue_projects,  "bambu_network_get_print_queue_projects");
    BIND(delete_print_queue_project,"bambu_network_delete_print_queue_project");
    BIND(get_filament_spools,       "bambu_network_get_filament_spools");
    BIND(get_printer_firmware,      "bambu_network_get_printer_firmware");
    BIND(get_model_mall_home_url,   "bambu_network_get_model_mall_home_url");
    BIND(get_studio_info_url,       "bambu_network_get_studio_info_url");
    BIND(get_filament_config,       "bambu_network_get_filament_config");
    BIND(track_remove_files,        "bambu_network_track_remove_files");
    BIND(get_child_registration_key,"bambu_network_get_child_registration_key");
    BIND(get_subtask_info,          "bambu_network_get_subtask_info");
    BIND(get_oss_config,            "bambu_network_get_oss_config");
    BIND(get_mw_user_preference,    "bambu_network_get_mw_user_preference");
    BIND(sync_slot_mappings,        "bambu_network_sync_slot_mappings");
    BIND(put_rating_picture_oss,    "bambu_network_put_rating_picture_oss");
    BIND(create_filament_spool,     "bambu_network_create_filament_spool");
    BIND(update_filament_spool,     "bambu_network_update_filament_spool");
    BIND(get_slice_info,            "bambu_network_get_slice_info");
    BIND(get_user_presets,          "bambu_network_get_user_presets");
    BIND(update_print_queue_project,"bambu_network_update_print_queue_project");
    BIND(sort_print_queue_project,  "bambu_network_sort_print_queue_project");
    BIND(delete_unavailable_print_queue_plates, "bambu_network_delete_unavailable_print_queue_plates");
    BIND(download_print_queue_config, "bambu_network_download_print_queue_config");
    BIND(update_print_queue_plate,  "bambu_network_update_print_queue_plate");
    BIND(sort_print_queue_plate,    "bambu_network_sort_print_queue_plate");
    BIND(delete_print_queue_plate,  "bambu_network_delete_print_queue_plate");
    BIND(extract_print_queue_plate, "bambu_network_extract_print_queue_plate");
    BIND(get_print_queue_model_profile, "bambu_network_get_print_queue_model_profile");
    BIND(get_model_publish_url,     "bambu_network_get_model_publish_url");
    BIND(request_bind_ticket,       "bambu_network_request_bind_ticket");
    BIND(delete_setting,            "bambu_network_delete_setting");
    BIND(get_model_mall_detail_url, "bambu_network_get_model_mall_detail_url");
    BIND(get_soft_match_pending,    "bambu_network_get_soft_match_pending");
    BIND(post_device_region,        "bambu_network_post_device_region");
    BIND(get_my_message,            "bambu_network_get_my_message");
    BIND(check_user_task_report,    "bambu_network_check_user_task_report");
    BIND(get_user_selected_machine, "bambu_network_get_user_selected_machine");
    BIND(bind,                    "bambu_network_bind");
    BIND(unbind,                  "bambu_network_unbind");
    BIND(get_user_info,           "bambu_network_get_user_info");
    BIND(modify_printer_name,     "bambu_network_modify_printer_name");
    BIND(get_camera_url,          "bambu_network_get_camera_url");
    BIND(install_device_cert,     "bambu_network_install_device_cert");
    BIND(set_extra_http_header,   "bambu_network_set_extra_http_header");
    BIND(get_my_token,            "bambu_network_get_my_token");
    BIND(get_my_profile,          "bambu_network_get_my_profile");
    BIND(build_login_info,        "bambu_network_build_login_info");
    BIND(set_on_ssdp_msg_fn,      "bambu_network_set_on_ssdp_msg_fn");
    BIND(set_on_user_login_fn,    "bambu_network_set_on_user_login_fn");
    BIND(set_on_printer_connected_fn, "bambu_network_set_on_printer_connected_fn");
    BIND(set_on_server_connected_fn,  "bambu_network_set_on_server_connected_fn");
    BIND(set_on_http_error_fn,    "bambu_network_set_on_http_error_fn");
    BIND(set_get_country_code_fn, "bambu_network_set_get_country_code_fn");
    BIND(set_on_subscribe_failure_fn, "bambu_network_set_on_subscribe_failure_fn");
    BIND(set_on_message_fn,       "bambu_network_set_on_message_fn");
    BIND(set_on_user_message_fn,  "bambu_network_set_on_user_message_fn");
    BIND(set_on_local_connect_fn, "bambu_network_set_on_local_connect_fn");
    BIND(set_on_local_message_fn, "bambu_network_set_on_local_message_fn");
    BIND(set_queue_on_main_fn,    "bambu_network_set_queue_on_main_fn");
    BIND(set_server_callback,     "bambu_network_set_server_callback");

    if (!api.create_agent) { send_event("fatal", "create_agent symbol missing"); return 1; }

    mkdir(cfg_dir.c_str(), 0700);
    std::string logdir = cfg_dir + "/log";
    mkdir(logdir.c_str(), 0700);

    void* agent = api.create_agent(logdir);
    if (!agent) { send_event("fatal", "create_agent returned null"); return 1; }

    // Order matters and mirrors GUI_App::on_init_network():
    //   set_config_dir -> init_log -> set_cert_file -> callbacks -> set_country_code -> start
    // Skipping set_cert_file leaves the plugin without its TLS material and every
    // cloud call fails at the socket (observed: get_my_token rc=-1 http=0).
    if (api.set_config_dir)  api.set_config_dir(agent, cfg_dir);
    if (api.init_log)        api.init_log(agent);
    {
        const char* env_cert = getenv("B3D_CERT_DIR");
        std::string cert_dir = env_cert ? env_cert : "/opt/b3d/plugin/resources/cert";
        if (api.set_cert_file) {
            int cr = api.set_cert_file(agent, cert_dir, "slicer_base64.cer");
            LOG("set_cert_file(%s, slicer_base64.cer) -> %d", cert_dir.c_str(), cr);
        }
    }
    if (api.set_country_code) api.set_country_code(agent, g_country);

    // GUI_App::init_http_extra_header() -> set_extra_http_header(). Without these the
    // token endpoints reject the request (observed: get_my_token rc=-1 http=0).
    if (api.set_extra_http_header) {
        std::map<std::string, std::string> h;
        h["X-BBL-Client-Type"]    = "slicer";
        h["X-BBL-Client-Name"]    = "BambuStudio";
        h["X-BBL-Client-Version"] = B3D_CLIENT_VERSION;
        h["X-BBL-OS-Type"]        = "linux";
        h["X-BBL-OS-Version"]     = "6.0.0";
        h["X-BBL-Device-ID"]      = g_slicer_uuid;
        h["X-BBL-Language"]       = "zh_CN";
        int hr = api.set_extra_http_header(agent, h);
        LOG("set_extra_http_header -> %d (device-id=%s)", hr, g_slicer_uuid.c_str());
    }

    // Callbacks: everything becomes an event line. The gateway decides what the page sees.
    if (api.set_on_message_fn) api.set_on_message_fn(agent, [](std::string dev, std::string msg) {
        send_event("message", dev + "\t" + msg);
    });
    if (api.set_on_user_message_fn) api.set_on_user_message_fn(agent, [](std::string dev, std::string msg) {
        send_event("user_message", dev + "\t" + msg);
    });
    if (api.set_on_user_login_fn) api.set_on_user_login_fn(agent, [](int online, bool login) {
        send_event("user_login", std::to_string(online) + "\t" + (login ? "1" : "0"));
    });
    if (api.set_on_server_connected_fn) api.set_on_server_connected_fn(agent, [](int code, int reason) {
        send_event("server_connected", std::to_string(code) + "\t" + std::to_string(reason));
    });
    if (api.set_on_printer_connected_fn) api.set_on_printer_connected_fn(agent, [](std::string topic) {
        send_event("printer_connected", topic);
    });
    if (api.set_on_local_connect_fn) api.set_on_local_connect_fn(agent, [](int st, std::string dev, std::string msg) {
        send_event("local_connect", std::to_string(st) + "\t" + dev + "\t" + msg);
    });
    if (api.set_on_local_message_fn) api.set_on_local_message_fn(agent, [](std::string dev, std::string msg) {
        send_event("local_message", dev + "\t" + msg);
    });
    if (api.set_on_ssdp_msg_fn) api.set_on_ssdp_msg_fn(agent, [](std::string info) {
        send_event("ssdp", info);
    });
    if (api.set_on_http_error_fn) api.set_on_http_error_fn(agent, [](unsigned code, std::string body) {
        send_event("http_error", std::to_string(code) + "\t" + body);
    });
    if (api.set_on_subscribe_failure_fn) api.set_on_subscribe_failure_fn(agent, [](std::string topic) {
        send_event("subscribe_failed", topic);
    });
    if (api.set_get_country_code_fn) api.set_get_country_code_fn(agent, [] { return g_country; });
    if (api.set_queue_on_main_fn) api.set_queue_on_main_fn(agent, [](std::function<void()> fn) {
        g_main.post(std::move(fn));
    });
    if (api.set_server_callback) api.set_server_callback(agent, [](std::string url, int status) {
        send_event("server_error", url + "\t" + std::to_string(status));
    });

    if (api.start) api.start(agent);

    // api.start() returns immediately; the plugin initialises asynchronously (it sets
    // up TLS, reads its config, opens the server socket). Emitting "ready" right here
    // made the first cloud_call after a cold start time out - observed after a restart,
    // where the first request answered "" and every later one was fine.
    //
    // Kick off the connection and announce immediately. Do NOT wait here.
    //
    // An earlier version polled up to 10 s before announcing; that blocked the read
    // loop for the first ten seconds of every session, so commands sent right after
    // connecting timed out - measured as version/server_connected/host all returning
    // "timeout" while connect_server still answered -2. The wait made the cold start
    // worse, not better.
    //
    // The right shape is: start it, say so, and let the caller see the state it is in.
    if (api.connect_server && api.is_server_connected && !api.is_server_connected(agent))
        api.connect_server(agent);

    std::string ver = api.get_version ? api.get_version() : "?";
    LOG("session ready (server_connected=%d)",
        api.is_server_connected ? (int)api.is_server_connected(agent) : -1);
    send_event("ready", ver);

    // ── read loop ───────────────────────────────────────────────────────────
    std::string buf;
    char tmp[8192];
    for (;;) {
        // A session that goes quiet must not pin a process forever: with four
        // idle tabs we measured four live children and a container that never
        // dropped back to baseline. Poll with a deadline instead of blocking.
        struct pollfd pf{ fd, POLLIN, 0 };
        int pr = poll(&pf, 1, 1000);
        if (pr == 0) {
            g_idle_ms += 1000;
            if (g_idle_ms >= kIdleTimeoutMs) { LOG("session idle, closing"); break; }
            continue;
        }
        if (pr < 0) { if (errno == EINTR) continue; break; }
        g_idle_ms = 0;
        ssize_t n = read(fd, tmp, sizeof tmp);
        if (n <= 0) break;
        buf.append(tmp, (size_t)n);
        size_t nl;
        while ((nl = buf.find('\n')) != std::string::npos) {
            std::string line = buf.substr(0, nl);
            buf.erase(0, nl + 1);
            auto parts = proto::split(line, '\t', 3);
            if (parts.size() < 2) continue;
            const std::string& id = parts[0];
            const std::string& cmd = parts[1];
            const std::string payload = parts.size() > 2 ? parts[2] : std::string();

            if (cmd == "ping")              send_ok(id, "pong");
            else if (cmd == "settle") {
                std::this_thread::sleep_for(std::chrono::milliseconds(atoi(payload.c_str())));
                send_ok(id, "settled");
            }
            else if (cmd == "version")      send_ok(id, api.get_version ? api.get_version() : "");
            else if (cmd == "is_login")     send_ok(id, api.is_user_login ? (api.is_user_login(agent) ? "1" : "0") : "0");
            else if (cmd == "host")         send_ok(id, api.get_bambulab_host ? api.get_bambulab_host(agent) : "");
            else if (cmd == "user_id")      send_ok(id, api.get_user_id ? api.get_user_id(agent) : "");
            else if (cmd == "user_name")    send_ok(id, api.get_user_name ? api.get_user_name(agent) : "");
            else if (cmd == "server_connected")
                send_ok(id, api.is_server_connected ? (api.is_server_connected(agent) ? "1" : "0") : "0");
            else if (cmd == "connect_server")
                send_ok(id, std::to_string(api.connect_server ? api.connect_server(agent) : -1));
            else if (cmd == "refresh_connection")
                send_ok(id, std::to_string(api.refresh_connection ? api.refresh_connection(agent) : -1));
            else if (cmd == "set_country") { g_country = payload;
                send_ok(id, std::to_string(api.set_country_code ? api.set_country_code(agent, payload) : -1)); }
            else if (cmd == "change_user")
                send_ok(id, std::to_string(api.change_user ? api.change_user(agent, payload) : -1));
            else if (cmd == "logout")
                send_ok(id, std::to_string(api.user_logout ? api.user_logout(agent, true) : -1));
            else if (cmd == "ticket_login") {
                // Official path (GUI_App::handle_script_message -> HttpServer::TicketLoginTask):
                //   ticket -> get_my_token -> accessToken -> get_my_profile -> login_info -> change_user
                if (!api.get_my_token || !api.get_my_profile || !api.change_user) {
                    send_err(id, "UNSUPPORTED:ticket login symbols missing");
                    continue;
                }
                // The token endpoints need the plugin's HTTP stack up. Bring the
                // server connection up first; ignore the rc, the calls below report
                // the real failure.
                if (api.connect_server && !(api.is_server_connected && api.is_server_connected(agent)))
                    api.connect_server(agent);
                unsigned tc = 0; std::string tbody;
                int trc = api.get_my_token(agent, payload, &tc, &tbody);
                if (trc < 0 || tbody.empty()) {
                    send_err(id, "TICKET_FAILED:get_my_token rc=" + std::to_string(trc)
                                 + " http=" + std::to_string(tc));
                    continue;
                }
                auto jt = nlohmann::json::parse(tbody, nullptr, false);
                if (jt.is_discarded() || !jt.contains("accessToken")) {
                    send_err(id, "TICKET_BAD_JSON:no accessToken");
                    continue;
                }
                std::string access  = jt.value("accessToken",  std::string());
                std::string refresh = jt.value("refreshToken", std::string());
                long long   expin   = jt.value("expiresIn", 0LL);
                long long   rexpin  = jt.value("refreshExpiresIn", 0LL);

                unsigned pc = 0; std::string pbody;
                int prc = api.get_my_profile(agent, access, &pc, &pbody);
                if (prc < 0 || pbody.empty()) {
                    send_err(id, "PROFILE_FAILED:get_my_profile rc=" + std::to_string(prc)
                                 + " http=" + std::to_string(pc));
                    continue;
                }
                auto jp = nlohmann::json::parse(pbody, nullptr, false);
                if (jp.is_discarded()) { send_err(id, "PROFILE_BAD_JSON"); continue; }

                nlohmann::json info;
                info["data"]["refresh_token"]      = refresh;
                info["data"]["token"]              = access;
                info["data"]["expires_in"]         = std::to_string(expin);
                info["data"]["refresh_expires_in"] = std::to_string(rexpin);
                info["data"]["user"]["uid"]        = jp.value("uidStr", std::string());
                info["data"]["user"]["name"]       = jp.value("name", std::string());
                info["data"]["user"]["account"]    = jp.value("account", std::string());
                info["data"]["user"]["avatar"]     = jp.value("avatar", std::string());

                int crc = api.change_user(agent, info.dump());
                bool ok = api.is_user_login && api.is_user_login(agent);
                // Remember who signed in. The page asks for this separately through
                // bambu_network_build_login_info, and without it a successful ticket
                // left the UI showing a signed-out account - the login "did nothing".
                if (ok) g_login_info = info.dump();
                else    g_login_info.clear();
                send_ok(id, std::to_string(crc) + "\t" + (ok ? "1" : "0") + "\t" + info.dump());
            }
            else if (cmd == "login_info") {
                // Who is signed in. Ask the plugin first: it holds the session, so it
                // answers for a ticket login AND for a seeded one. Reconstructing the
                // reply from g_login_info only ever worked for the ticket path, which
                // is why a seeded session that was demonstrably signed in
                // (is_login=1, real user_id) still made the UI show a sign-in screen.
                // g_login_info stays as the fallback: it is the exact payload the
                // ticket exchange already produced.
                std::string from_plugin;
                if (api.build_login_info) {
                    bool ok = false;
                    from_plugin = crash_isolated([&] { return api.build_login_info(agent); }, &ok);
                    if (!ok) from_plugin.clear();
                }
                // The payload carries an avatar URL on public-cdn.bblmw.cn. Rewrite it to
                // the same path on this host: the browser's request to the CDN comes back
                // 404 (referer checking, measured) and a third-party fetch is not something
                // this deployment should make anyway. nginx serves /b3d-avatar/ by proxying
                // the CDN server-side, so the picture stays real and the page stays local.
                auto localise_avatar = [](std::string s) {
                    static const std::string kCdn  = "https://public-cdn.bblmw.cn/";
                    static const std::string kLocal = "/b3d-avatar/";
                    for (size_t p = s.find(kCdn); p != std::string::npos; p = s.find(kCdn, p + kLocal.size()))
                        s.replace(p, kCdn.size(), kLocal);
                    return s;
                };
                if (!from_plugin.empty() && from_plugin.find("\"data\"") != std::string::npos) {
                    send_ok(id, localise_avatar(from_plugin));
                } else if (!g_login_info.empty()) {
                    send_ok(id, localise_avatar(g_login_info));
                } else if (api.is_user_login && api.is_user_login(agent) && api.get_user_id) {
                    // The plugin answered is_user_login=1 but build_login_info came back
                    // empty or crashed - measured intermittently under concurrent sessions
                    // (1 in 8, with is_login=1 in the very same session). Falling through to
                    // "signed out" there is wrong: the user IS signed in, so the UI would
                    // show a sign-in screen for a live session and then fetch the avatar
                    // from whatever stale URL it had.
                    //
                    // Build a minimal truthful payload from what the plugin does answer
                    // reliably, rather than claiming nobody is signed in.
                    std::string uid = api.get_user_id(agent);
                    std::string nm  = api.get_user_name ? api.get_user_name(agent) : std::string();
                    if (!uid.empty() || !nm.empty()) {
                        std::string s = std::string("{\"command\":\"studio_userlogin\",\"data\":{\"avatar\":\"\",\"name\":\"")
                                      + (nm.empty() ? uid : nm)
                                      + std::string("\"},\"sequence_id\":\"0\"}");
                        LOG("login_info: build_login_info empty (is_login=1), answered from user_id/name");
                        send_ok(id, s);
                    } else {
                        send_ok(id, "{\"result\":0,\"data\":{}}");
                    }
                } else {
                    // Signed out: a well-formed reply, never an error - the page treats a
                    // malformed reply as "no user" and shows the sign-in screen.
                    send_ok(id, "{\"result\":0,\"data\":{}}");
                }
            }
            else if (cmd == "login_cmd") {
                if (!api.build_login_cmd) { send_ok(id, ""); continue; }
                bool ok = false;
                std::string s = crash_isolated([&] { return api.build_login_cmd(agent); }, &ok);
                if (!ok) { send_err(id, "LOGIN_CMD_CRASHED:plugin segfaulted (not signed in)"); continue; }
                // This reply is the identity payload the sidebar shows, and it is what
                // b3d-login-bridge.js answers get_login_info with - not the login_info
                // command. Its avatar field therefore has to be localised here as well,
                // or the page fetches public-cdn.bblmw.cn directly (measured: a 404, and a
                // third-party request the deployment must not make). Keeping the rewrite
                // inline rather than sharing a lambda avoids a second copy going stale.
                {
                    static const std::string kCdn   = "https://public-cdn.bblmw.cn/";
                    static const std::string kLocal = "/b3d-avatar/";
                    for (size_t p = s.find(kCdn); p != std::string::npos; p = s.find(kCdn, p + kLocal.size()))
                        s.replace(p, kCdn.size(), kLocal);
                }
                send_ok(id, s);
            }
            else if (cmd == "logout_cmd") {
                if (!api.build_logout_cmd) { send_ok(id, ""); continue; }
                bool ok = false;
                std::string s = crash_isolated([&] { return api.build_logout_cmd(agent); }, &ok);
                if (!ok) send_err(id, "LOGOUT_CMD_CRASHED");
                else send_ok(id, s);
            }
            else if (cmd == "start_subscribe")
                send_ok(id, std::to_string(api.start_subscribe ? api.start_subscribe(agent, payload) : -1));
            else if (cmd == "stop_subscribe")
                send_ok(id, std::to_string(api.stop_subscribe ? api.stop_subscribe(agent, payload) : -1));
            else if (cmd == "add_subscribe" || cmd == "del_subscribe") {
                std::vector<std::string> lst;
                auto sp = proto::split(payload, ',', 10000);
                for (auto& s : sp) if (!s.empty()) lst.push_back(s);
                int rc = (cmd == "add_subscribe")
                       ? (api.add_subscribe ? api.add_subscribe(agent, lst) : -1)
                       : (api.del_subscribe ? api.del_subscribe(agent, lst) : -1);
                send_ok(id, std::to_string(rc));
            }
            else if (cmd == "send_message") {
                // payload = dev_id \t json \t qos \t flag
                auto p = proto::split(payload, '\t', 4);
                if (p.size() < 4) { send_err(id, "BADARGS:need dev_id/json/qos/flag"); continue; }
                int rc = api.send_message
                       ? api.send_message(agent, p[0], p[1], atoi(p[2].c_str()), atoi(p[3].c_str()))
                       : -1;
                send_ok(id, std::to_string(rc));
            }
            else if (cmd == "send_message_to_printer") {
                auto p = proto::split(payload, '\t', 4);
                if (p.size() < 4) { send_err(id, "BADARGS"); continue; }
                int rc = api.send_message_to_printer
                       ? api.send_message_to_printer(agent, p[0], p[1], atoi(p[2].c_str()), atoi(p[3].c_str()))
                       : -1;
                send_ok(id, std::to_string(rc));
            }
            else if (cmd == "connect_printer") {
                // payload = dev_id \t ip \t user \t pass \t ssl
                auto p = proto::split(payload, '\t', 5);
                if (p.size() < 5) { send_err(id, "BADARGS"); continue; }
                int rc = api.connect_printer
                       ? api.connect_printer(agent, p[0], p[1], p[2], p[3], p[4] == "1")
                       : -1;
                send_ok(id, std::to_string(rc));
            }
            else if (cmd == "disconnect_printer")
                send_ok(id, std::to_string(api.disconnect_printer ? api.disconnect_printer(agent) : -1));
            else if (cmd == "start_discovery")
                send_ok(id, (api.start_discovery && api.start_discovery(agent, payload == "1", false)) ? "1" : "0");
            else if (cmd == "multi_machine") {
                if (api.enable_multi_machine) api.enable_multi_machine(agent, payload == "1");
                send_ok(id, "ok");
            }
            else if (cmd == "select_machine")
                send_ok(id, std::to_string(api.set_user_selected_machine
                                          ? api.set_user_selected_machine(agent, payload) : -1));
            else if (cmd == "ping_bind") {
                // Reaches the Bambu API; measured ~1.3 s steady. Bounded so an unresponsive
                // endpoint cannot hold the session thread past the budget.
                bool pok = false;
                std::string pv = crash_isolated_ms([&]() -> std::string {
                    return api.ping_bind ? std::to_string(api.ping_bind(agent, payload)) : std::string("-1");
                }, &pok, 6000);
                send_ok(id, pok ? pv : std::string("-1"));
            }
            else if (cmd == "bind_detect") {
                detectResult dr;
                int rc = api.bind_detect ? api.bind_detect(agent, payload, "", dr) : -1;
                send_ok(id, std::to_string(rc) + "\t" + dr.result_msg + "\t" + dr.dev_id + "\t"
                            + dr.model_id + "\t" + dr.dev_name + "\t" + dr.bind_state);
            }
            else if (cmd == "bind_ticket") {
                // Must dlsym on the plugin HANDLE. RTLD_DEFAULT searches the
                // global scope, which does not include a RTLD_LOCAL library, so
                // the old code always returned -99 even though the symbol exists.
                std::string t;
                typedef int (*FnReqBindTicket)(void*, std::string*);
                auto fn = (FnReqBindTicket)dlsym(h, "bambu_network_request_bind_ticket");
                int rc = fn ? fn(agent, &t) : -99;
                send_ok(id, std::to_string(rc) + "\t" + t);
            }
            else if (cmd == "print_info") {
                unsigned code = 0; std::string body;
                int rc = api.get_user_print_info ? api.get_user_print_info(agent, &code, &body) : -1;
                send_ok(id, std::to_string(rc) + "\t" + std::to_string(code) + "\t" + body);
            }
            else if (cmd == "user_tasks") {
                // payload = dev_id \t status \t offset \t limit
                auto p = proto::split(payload, '\t', 4);
                TaskQueryParams q;
                if (p.size() >= 1) q.dev_id = p[0];
                if (p.size() >= 2) q.status = atoi(p[1].c_str());
                if (p.size() >= 3) q.offset = atoi(p[2].c_str());
                if (p.size() >= 4) q.limit  = atoi(p[3].c_str());
                std::string body;
                int rc = api.get_user_tasks ? api.get_user_tasks(agent, q, &body) : -1;
                send_ok(id, std::to_string(rc) + "\t" + body);
            }
            else if (cmd == "camera_url") {
                std::string got;
                std::mutex m; std::atomic<bool> done{false};
                int rc = api.get_camera_url
                       ? api.get_camera_url(agent, payload, [&](std::string u) {
                             { std::lock_guard<std::mutex> lk(m); got = u; } done = true; })
                       : -1;
                for (int i = 0; i < 50 && !done; ++i)
                    std::this_thread::sleep_for(std::chrono::milliseconds(20));
                send_ok(id, std::to_string(rc) + "\t" + got);
            }
            else if (cmd == "install_cert") {
                if (api.install_device_cert) api.install_device_cert(agent, payload, true);
                send_ok(id, "ok");
            }
            else if (cmd == "query_bind") {
                unsigned code = 0; std::string body;
                int rc = api.query_bind_status
                       ? api.query_bind_status(agent, {payload}, &code, &body) : -1;
                send_ok(id, std::to_string(rc) + "\t" + std::to_string(code) + "\t" + body);
            }
            else if (cmd == "task_plate_index") {
                int idx = -1;
                int rc = api.get_task_plate_index ? api.get_task_plate_index(agent, payload, &idx) : -1;
                send_ok(id, std::to_string(rc) + "	" + std::to_string(idx));
            }
            else if (cmd == "sync_slots") {
                // payload = devId \t item1;item2;...
                // item    = amsSn|slotId|spoolId|rfid|amsId|amsType
                auto p = proto::split(payload, '\t', 2);
                SlotMappingsSyncParams q;
                if (p.size() > 0) q.devId = p[0];
                if (p.size() > 1) {
                    // max_parts <= 1 returns the input unsplit, so 0 would yield one giant item.
                    // 10000 is the ceiling the existing multi-value split uses.
                    auto items = proto::split(p[1], ';', 10000);
                    for (auto &it : items) {
                        if (it.empty()) continue;
                        auto fv = proto::split(it, '|', 6);
                        SlotMappingItem m;
                        if (fv.size() > 0) m.amsSn  = fv[0];
                        if (fv.size() > 1) m.slotId = fv[1];
                        if (fv.size() > 2) m.spoolId = atoi(fv[2].c_str());
                        if (fv.size() > 3) m.rfid   = fv[3];
                        if (fv.size() > 4) m.amsId  = atoi(fv[4].c_str());
                        if (fv.size() > 5) m.amsType = atoi(fv[5].c_str());
                        q.mappings.push_back(m);
                    }
                }
                std::string body;
                int rc = api.sync_slot_mappings ? api.sync_slot_mappings(agent, q, &body) : -1;
                send_ok(id, std::to_string(rc) + "\t" + std::to_string((int) q.mappings.size()) + "\t" + body);
            }
            else if (cmd == "rating_picture_oss") {
                // payload = model_id \t profile_id
                // reply  = rc \t http \t config \t pic_oss_path \t error
                auto p = proto::split(payload, '\t', 2);
                std::string model_id = p.size() > 0 ? p[0] : std::string();
                int profile_id = p.size() > 1 ? atoi(p[1].c_str()) : 0;
                std::string config, pic_path, err;
                unsigned code = 0;
                int rc = api.put_rating_picture_oss
                       ? api.put_rating_picture_oss(agent, config, pic_path, model_id, profile_id, code, err) : -1;
                send_ok(id, std::to_string(rc) + "\t" + std::to_string(code) + "\t"
                            + config + "\t" + pic_path + "\t" + err);
            }
            else if (cmd == "oss_config") {
                // payload = country_code. Reply = rc \t http_code \t config \t http_error
                std::string config, http_error;
                unsigned code = 0;
                int rc = api.get_oss_config
                       ? api.get_oss_config(agent, config, payload, code, http_error) : -1;
                send_ok(id, std::to_string(rc) + "\t" + std::to_string(code)
                            + "\t" + config + "\t" + http_error);
            }
            else if (cmd == "filament_create") {
                // payload = request_body (JSON). NetworkAgent.hpp:98.
                std::string body;
                int rc = api.create_filament_spool ? api.create_filament_spool(agent, payload, &body) : -1;
                send_ok(id, std::to_string(rc) + "\t" + body);
            }
            else if (cmd == "filament_update") {
                // payload = spool_id \t request_body. NetworkAgent.hpp:99.
                auto p = proto::split(payload, '\t', 2);
                std::string id_part = p.size() > 0 ? p[0] : std::string();
                std::string body_part = p.size() > 1 ? p[1] : std::string();
                std::string body;
                int rc = api.update_filament_spool
                       ? api.update_filament_spool(agent, id_part, body_part, &body) : -1;
                send_ok(id, std::to_string(rc) + "\t" + body);
            }
            else if (cmd == "slice_info") {
                // payload = project_id \t profile_id \t plate_index. NetworkAgent.hpp:108.
                auto p = proto::split(payload, '\t', 3);
                std::string proj = p.size() > 0 ? p[0] : std::string();
                std::string prof = p.size() > 1 ? p[1] : std::string();
                int plate = p.size() > 2 ? atoi(p[2].c_str()) : 0;
                std::string slice_json;
                int rc = api.get_slice_info
                       ? api.get_slice_info(agent, proj, prof, plate, &slice_json) : -1;
                send_ok(id, std::to_string(rc) + "\t" + slice_json);
            }
            else if (cmd == "user_presets") {
                // Serialise inside the isolated child so a hang costs 800 ms and a crash costs
                // nothing. On failure the reply is "{}" - an empty preset set, not an error.
                bool ok = false;
                std::string body = crash_isolated([&] {
                    std::map<std::string, std::map<std::string, std::string>> presets;
                    int rc = api.get_user_presets ? api.get_user_presets(agent, &presets) : -1;
                    nlohmann::json j = nlohmann::json::object();
                    for (auto &cat : presets) {
                        nlohmann::json inner = nlohmann::json::object();
                        for (auto &kv : cat.second) inner[kv.first] = kv.second;
                        j[cat.first] = inner;
                    }
                    return std::to_string(rc) + "\t" + j.dump();
                }, &ok);
                if (!ok || body.empty()) body = "-1\t{}";
                send_ok(id, body);
            }
            else if (cmd == "project_update") {
                // payload = project_id \t title
                auto p = proto::split(payload, '\t', 2);
                PrintQueueProjectUpdateParams q;
                if (p.size() > 0) q.project_id = (int64_t) strtoll(p[0].c_str(), NULL, 10);
                if (p.size() > 1) q.title = p[1];
                std::string body;
                int rc = api.update_print_queue_project ? api.update_print_queue_project(agent, q, &body) : -1;
                send_ok(id, std::to_string(rc) + "\t" + body);
            }
            else if (cmd == "project_sort") {
                auto p = proto::split(payload, '\t', 2);
                PrintQueueProjectSortParams q;
                if (p.size() > 0) q.project_id = (int64_t) strtoll(p[0].c_str(), NULL, 10);
                if (p.size() > 1) q.prev_project_id = (int64_t) strtoll(p[1].c_str(), NULL, 10);
                std::string body;
                int rc = api.sort_print_queue_project ? api.sort_print_queue_project(agent, q, &body) : -1;
                send_ok(id, std::to_string(rc) + "\t" + body);
            }
            else if (cmd == "unavailable_plates_delete") {
                PrintQueueUnavailablePlatesDeleteParams q;
                q.device_id = payload;
                std::string body;
                int rc = api.delete_unavailable_print_queue_plates
                       ? api.delete_unavailable_print_queue_plates(agent, q, &body) : -1;
                send_ok(id, std::to_string(rc) + "\t" + body);
            }
            else if (cmd == "queue_config_download") {
                PrintQueueConfigDownloadParams q;
                q.url = payload;
                std::string body;
                int rc = api.download_print_queue_config
                       ? api.download_print_queue_config(agent, q, &body) : -1;
                send_ok(id, std::to_string(rc) + "\t" + body);
            }
            else if (cmd == "plate_update") {
                // payload = plate_id \t title
                auto p = proto::split(payload, '\t', 2);
                PrintQueuePlateUpdateParams q;
                if (p.size() > 0) q.plate_id = (int64_t) strtoll(p[0].c_str(), NULL, 10);
                if (p.size() > 1) q.title = p[1];
                std::string body;
                int rc = api.update_print_queue_plate ? api.update_print_queue_plate(agent, q, &body) : -1;
                send_ok(id, std::to_string(rc) + "\t" + body);
            }
            else if (cmd == "plate_sort") {
                // payload = plate_id \t project_id \t prev_plate_id
                auto p = proto::split(payload, '\t', 3);
                PrintQueuePlateSortParams q;
                if (p.size() > 0) q.plate_id = (int64_t) strtoll(p[0].c_str(), NULL, 10);
                if (p.size() > 1) q.project_id = (int64_t) strtoll(p[1].c_str(), NULL, 10);
                if (p.size() > 2) q.prev_plate_id = (int64_t) strtoll(p[2].c_str(), NULL, 10);
                std::string body;
                int rc = api.sort_print_queue_plate ? api.sort_print_queue_plate(agent, q, &body) : -1;
                send_ok(id, std::to_string(rc) + "\t" + body);
            }
            else if (cmd == "plate_delete") {
                PrintQueuePlateDeleteParams q;
                q.plate_id = (int64_t) strtoll(payload.c_str(), NULL, 10);
                std::string body;
                int rc = api.delete_print_queue_plate ? api.delete_print_queue_plate(agent, q, &body) : -1;
                send_ok(id, std::to_string(rc) + "\t" + body);
            }
            else if (cmd == "plate_extract") {
                // payload = plate_id \t title \t cover \t prev_project_id
                auto p = proto::split(payload, '\t', 4);
                PrintQueuePlateExtractParams q;
                if (p.size() > 0) q.plate_id = (int64_t) strtoll(p[0].c_str(), NULL, 10);
                if (p.size() > 1) q.title = p[1];
                if (p.size() > 2) q.cover = p[2];
                if (p.size() > 3) q.prev_project_id = (int64_t) strtoll(p[3].c_str(), NULL, 10);
                std::string body;
                int rc = api.extract_print_queue_plate ? api.extract_print_queue_plate(agent, q, &body) : -1;
                send_ok(id, std::to_string(rc) + "\t" + body);
            }
            else if (cmd == "model_profile") {
                // payload = profile_id \t model_id
                auto p = proto::split(payload, '\t', 2);
                PrintQueueModelProfileQueryParams q;
                if (p.size() > 0) q.profile_id = (int64_t) strtoll(p[0].c_str(), NULL, 10);
                if (p.size() > 1) q.model_id = p[1];
                std::string body;
                int rc = api.get_print_queue_model_profile
                       ? api.get_print_queue_model_profile(agent, q, &body) : -1;
                send_ok(id, std::to_string(rc) + "\t" + body);
            }
            else if (cmd == "publish_url") {
                // NetworkAgent.hpp:109
                std::string url;
                int rc = api.get_model_publish_url ? api.get_model_publish_url(agent, &url) : -1;
                send_ok(id, std::to_string(rc) + "\t" + url);
            }
            else if (cmd == "bind_ticket") {
                // NetworkAgent.hpp:121 - the ticket the pairing flow hands to the cloud.
                std::string ticket;
                int rc = api.request_bind_ticket ? api.request_bind_ticket(agent, &ticket) : -1;
                send_ok(id, std::to_string(rc) + "\t" + ticket);
            }
            else if (cmd == "delete_setting") {
                // NetworkAgent.hpp: one string id, no body out.
                send_ok(id, std::to_string(api.delete_setting ? api.delete_setting(agent, payload) : -1));
            }
            else if (cmd == "mall_detail_url") {
                // NetworkAgent.hpp: url out first, then the id in.
                std::string url;
                int rc = api.get_model_mall_detail_url
                       ? api.get_model_mall_detail_url(agent, &url, payload) : -1;
                send_ok(id, std::to_string(rc) + "\t" + url);
            }
            else if (cmd == "soft_match_pending") {
                // payload = devId \t amsSn   (bambu_networking.hpp:445)
                auto p = proto::split(payload, '\t', 2);
                SoftMatchPendingParams q;
                if (p.size() > 0) q.devId = p[0];
                if (p.size() > 1) q.amsSn = p[1];
                std::string body;
                int rc = api.get_soft_match_pending
                       ? api.get_soft_match_pending(agent, q, &body) : -1;
                send_ok(id, std::to_string(rc) + "\t" + body);
            }
            else if (cmd == "device_region") {
                // payload = DeviceId \t ClientType \t country \t XClientCountry (:456)
                auto p = proto::split(payload, '\t', 4);
                DeviceRegionParams q;
                if (p.size() > 0) q.DeviceId = p[0];
                if (p.size() > 1) q.ClientType = p[1];
                if (p.size() > 2) q.country = p[2];
                if (p.size() > 3) q.XClientCountry = p[3];
                std::string body;
                int rc = api.post_device_region ? api.post_device_region(agent, q, &body) : -1;
                send_ok(id, std::to_string(rc) + "\t" + body);
            }
            else if (cmd == "mw_user_pref") {
                // Callback-shaped: answer immediately, deliver the payload as an event when the
                // plugin calls back. The captured id travels with the event so the page can match
                // it to the request it made, which the event_probe path alone could not do.
                std::string tag = payload.empty() ? std::string("0") : payload;
                int rc = -1;
                if (api.get_mw_user_preference) {
                    rc = api.get_mw_user_preference(agent, [tag](std::string body) {
                        send_event("mw_user_preference", tag + "\t" + body);
                    });
                }
                send_ok(id, std::to_string(rc) + "\taccepted\t" + tag);
            }
            else if (cmd == "event_probe") {
                // Kept as a permanent self-test of the async path, because nine callback-shaped
                // functions depend on it and there was previously no way to check it without one
                // of them. Measured end to end: the page receives
                // {"type":"event","name":"probe","payload":"<what it sent>"} and gets
                // reply=probe-accepted first, which is the ordering a real callback needs.
                send_ok(id, "probe-accepted");
                send_event("probe", payload.empty() ? std::string("hello") : payload);
            }
            else if (cmd == "track_remove_files") {
                // NetworkAgent.hpp:120 - no arguments at all.
                send_ok(id, std::to_string(api.track_remove_files ? api.track_remove_files(agent) : -1));
            }
            else if (cmd == "child_reg_key") {
                // NetworkAgent.hpp:141
                std::string body;
                int rc = api.get_child_registration_key
                       ? api.get_child_registration_key(agent, &body) : -1;
                send_ok(id, std::to_string(rc) + "\t" + body);
            }
            else if (cmd == "subtask_info") {
                // NetworkAgent.hpp:105: subtask_id in, task_json + http_code + body out
                std::string task_json, body;
                unsigned code = 0;
                int rc = api.get_subtask_info
                       ? api.get_subtask_info(agent, payload, &task_json, &code, &body) : -1;
                send_ok(id, std::to_string(rc) + "\t" + std::to_string(code) + "\t" + task_json + "\t" + body);
            }
            else if (cmd == "studio_info_url") {
                // NetworkAgent.hpp:78: std::string(void*)
                send_ok(id, api.get_studio_info_url ? api.get_studio_info_url(agent) : std::string());
            }
            else if (cmd == "filament_config") {
                // NetworkAgent.hpp:100: int(void*, std::string* http_body)
                std::string body;
                int rc = api.get_filament_config ? api.get_filament_config(agent, &body) : -1;
                send_ok(id, std::to_string(rc) + "\t" + body);
            }
            else if (cmd == "mall_home_url") {
                // NetworkAgent.hpp:115: int(void*, std::string* url)
                std::string url;
                int rc = api.get_model_mall_home_url
                       ? api.get_model_mall_home_url(agent, &url) : -1;
                send_ok(id, std::to_string(rc) + "\t" + url);
            }
            else if (cmd == "printer_firmware") {
                // payload = dev_id. NetworkAgent.hpp:101.
                unsigned code = 0; std::string body;
                int rc = api.get_printer_firmware
                       ? api.get_printer_firmware(agent, payload, &code, &body) : -1;
                send_ok(id, std::to_string(rc) + "\t" + std::to_string(code) + "\t" + body);
            }
            else if (cmd == "queue_projects") {
                // payload = device_id \t status \t offset \t limit (bambu_networking.hpp:315)
                auto p = proto::split(payload, '\t', 4);
                PrintQueueProjectsQueryParams q;
                if (p.size() > 0) q.device_id = p[0];
                if (p.size() > 1) q.status = p[1];
                if (p.size() > 2) q.offset = atoi(p[2].c_str());
                if (p.size() > 3) q.limit  = atoi(p[3].c_str());
                std::string body;
                int rc = api.get_print_queue_projects
                       ? api.get_print_queue_projects(agent, q, &body) : -1;
                send_ok(id, std::to_string(rc) + "\t" + body);
            }
            else if (cmd == "queue_delete_project") {
                // payload = project_id (:335)
                PrintQueueProjectDeleteParams q;
                q.project_id = (int64_t) strtoll(payload.c_str(), NULL, 10);
                std::string body;
                int rc = api.delete_print_queue_project
                       ? api.delete_print_queue_project(agent, q, &body) : -1;
                send_ok(id, std::to_string(rc) + "\t" + body);
            }
            else if (cmd == "filament_spools") {
                // payload = category \t status \t spool_id \t rfid \t offset \t limit (:389)
                auto p = proto::split(payload, '\t', 6);
                FilamentQueryParams q;
                if (p.size() > 0) q.category = p[0];
                if (p.size() > 1) q.status   = p[1];
                if (p.size() > 2) q.spool_id = p[2];
                if (p.size() > 3) q.rfid     = p[3];
                if (p.size() > 4) q.offset   = atoi(p[4].c_str());
                if (p.size() > 5) q.limit    = atoi(p[5].c_str());
                std::string body;
                int rc = api.get_filament_spools ? api.get_filament_spools(agent, q, &body) : -1;
                send_ok(id, std::to_string(rc) + "\t" + body);
            }
            else if (cmd == "report_consent") {
                // NetworkAgent.hpp:58, payload = expand string.
                send_ok(id, std::to_string(api.report_consent ? api.report_consent(agent, payload) : -1));
            }
            else if (cmd == "my_message") {
                // NetworkAgent.hpp:80: type \t after \t limit
                auto p = proto::split(payload, '\t', 3);
                int type  = p.size() > 0 ? atoi(p[0].c_str()) : 0;
                int after = p.size() > 1 ? atoi(p[1].c_str()) : 0;
                int limit = p.size() > 2 ? atoi(p[2].c_str()) : 20;
                unsigned code = 0; std::string body;
                int rc = api.get_my_message ? api.get_my_message(agent, type, after, limit, &code, &body) : -1;
                send_ok(id, std::to_string(rc) + "\t" + std::to_string(code) + "\t" + body);
            }
            else if (cmd == "task_report") {
                // NetworkAgent.hpp:81: int* task_id and bool* printable, both out-parameters.
                int task_id = -1; bool printable = false;
                int rc = api.check_user_task_report ? api.check_user_task_report(agent, &task_id, &printable) : -1;
                send_ok(id, std::to_string(rc) + "\t" + std::to_string(task_id) + "\t" + (printable ? "1" : "0"));
            }
            else if (cmd == "user_avatar") {
                // NetworkAgent.hpp:51: std::string(void*). The plugin returns a URL; localise it
                // for the same reason login_info and login_cmd do - the CDN is unreachable from
                // this deployment and a third-party fetch is not wanted.
                std::string s = api.get_user_avatar ? api.get_user_avatar(agent) : std::string();
                static const std::string kCdn   = "https://public-cdn.bblmw.cn/";
                static const std::string kLocal = "/b3d-avatar/";
                for (size_t p = s.find(kCdn); p != std::string::npos; p = s.find(kCdn, p + kLocal.size()))
                    s.replace(p, kCdn.size(), kLocal);
                send_ok(id, s);
            }
            else if (cmd == "user_nickname") {
                // NetworkAgent.hpp:52, which spells the symbol "nickanme". Command name here uses
                // the correct spelling; only the dlsym target has to match the app's typo.
                send_ok(id, api.get_user_nickanme ? api.get_user_nickanme(agent) : std::string());
            }
            else if (cmd == "selected_machine") {
                // NetworkAgent.hpp:63.
                send_ok(id, api.get_user_selected_machine ? api.get_user_selected_machine(agent) : std::string());
            }
            else if (cmd == "bind") {
                // payload = dev_ip 	 dev_id 	 dev_model 	 sec_link 	 timezone [	 improved]
                // Signature from NetworkAgent.hpp:60. timezone defaults to UTC because the
                // protocol field is optional and the plugin only uses it for display.
                auto p = proto::split(payload, '\t', 6);
                int rc = -1;
                if (p.size() >= 2) {
                    std::string dev_ip    = p[0];
                    std::string dev_id    = p[1];
                    std::string dev_model = p.size() > 2 ? p[2] : std::string();
                    std::string sec_link  = p.size() > 3 ? p[3] : std::string();
                    std::string timezone  = p.size() > 4 && !p[4].empty() ? p[4] : std::string("UTC");
                    bool improved = p.size() > 5 && p[5] == "1";
                    rc = api.bind ? api.bind(agent, dev_ip, dev_id, dev_model, sec_link,
                                             timezone, improved, nullptr) : -1;
                }
                send_ok(id, std::to_string(rc));
            }
            else if (cmd == "unbind") {
                // payload = dev_id. Signature from NetworkAgent.hpp:61.
                int rc = api.unbind ? api.unbind(agent, payload) : -1;
                send_ok(id, std::to_string(rc));
            }
            else if (cmd == "user_info") {
                // payload ignored. Signature from NetworkAgent.hpp:103: int(void*, int*).
                // The int out-parameter is an identifier, not an error code, so report both.
                int ident = -1;
                int rc = api.get_user_info ? api.get_user_info(agent, &ident) : -1;
                send_ok(id, std::to_string(rc) + "\t" + std::to_string(ident));
            }
            else if (cmd == "rename_printer") {
                auto p = proto::split(payload, '\t', 2);
                int rc = (p.size() == 2 && api.modify_printer_name)
                       ? api.modify_printer_name(agent, p[0], p[1]) : -1;
                send_ok(id, std::to_string(rc));
            }
            else if (cmd == "quit") { send_ok(id, "bye"); goto out; }
            else send_err(id, "UNKNOWN:" + cmd);
        }
    }
out:
    if (api.destroy_agent) api.destroy_agent(agent);
    return 0;
}

// ───────────────────────────── parent ───────────────────────────────────────
int main(int argc, char** argv) {
    std::string sock_path = (argc > 1) ? argv[1] : "/run/b3d/agentd.sock";
    std::string so_path   = (argc > 2) ? argv[2] : "/opt/b3d/plugin/libbambu_networking.so";
    std::string cfg_root  = (argc > 3) ? argv[3] : "/var/lib/b3d/agents";

    const char* lf = getenv("B3D_LOGFILE");
    if (lf) g_log_fd = open(lf, O_WRONLY | O_CREAT | O_APPEND, 0600);

    // Preload the plugin so every forked child inherits the mapping read-only.
    void* h = dlopen(so_path.c_str(), RTLD_LAZY | RTLD_LOCAL);
    if (!h) { LOG("FATAL dlopen %s: %s", so_path.c_str(), dlerror()); return 1; }
    LOG("plugin loaded, sock=%s so=%s cfg=%s", sock_path.c_str(), so_path.c_str(), cfg_root.c_str());

    mkdir("/run/b3d", 0755);
    mkdir(cfg_root.c_str(), 0700);

    signal(SIGPIPE, SIG_IGN);
    unlink(sock_path.c_str());
    int ls = socket(AF_UNIX, SOCK_STREAM, 0);
    if (ls < 0) { LOG("socket: %s", strerror(errno)); return 1; }
    sockaddr_un addr{};
    addr.sun_family = AF_UNIX;
    snprintf(addr.sun_path, sizeof addr.sun_path, "%s", sock_path.c_str());
    if (bind(ls, (sockaddr*)&addr, sizeof addr) < 0) { LOG("bind: %s", strerror(errno)); return 1; }
    chmod(sock_path.c_str(), 0666);
    if (listen(ls, 128) < 0) { LOG("listen: %s", strerror(errno)); return 1; }
    LOG("listening");

    // Reap children. The previous version called waitpid(-1, ..., 0) — blocking
    // with no children yet — which returns -1/EINTR immediately and killed the
    // loop, so every later session child stayed defunct (observed: 3 zombies).
    // SIGCHLD + WNOHANG is the right shape.
    sigset_t chld_set;
    sigemptyset(&chld_set);
    sigaddset(&chld_set, SIGCHLD);
    // sigwait only sees signals that are BLOCKED in every thread. Block it before
    // any thread exists so the reaper owns it exclusively.
    pthread_sigmask(SIG_BLOCK, &chld_set, nullptr);
    std::thread([chld_set] {
        sigset_t set = chld_set;
        for (;;) {
            // Block until at least one child changes state, then drain them all.
            int sig = 0;
            sigwait(&set, &sig);
            for (;;) {
                int st = 0;
                pid_t p = waitpid(-1, &st, WNOHANG);
                if (p <= 0) break;      // 0 = more running children, -1 = none
            }
        }
    }).detach();

    int seq = 0;
    for (;;) {
        int fd = accept(ls, nullptr, nullptr);
        if (fd < 0) { if (errno == EINTR) continue; break; }
        // seq restarts at 1 every boot, but the agents volume persists - so the next
        // number usually points at a directory a PREVIOUS visitor used. Reusing it
        // would hand the new visitor the old one's session (including a signed-in
        // token), which breaks the one guarantee this design makes. Pick a number
        // whose directory is missing or empty, and clear it before use.
        char dir[512];
        for (;;) {
            ++seq;
            snprintf(dir, sizeof dir, "%s/s%06d", cfg_root.c_str(), seq);
            DIR *d = opendir(dir);
            if (!d) break;                       // does not exist: free
            bool occupied = false;
            while (struct dirent *e = readdir(d)) {
                if (e->d_name[0] != '.') { occupied = true; break; }
            }
            closedir(d);
            if (!occupied) break;                // exists but empty: free
            if (seq > 999999) {                  // give up rather than reuse someone's
                LOG("no free session slot below 1000000; refusing to reuse one");
                close(fd);
                continue;
            }
        }

        // Optional seed: a config directory produced by a real BambuStudio sign-in.
        // The plugin keeps its session token inside set_config_dir(), so copying a
        // signed-in directory in BEFORE the agent initialises means that session
        // starts already logged in - no browser, no ticket, nothing stored by us.
        // Without this each session starts blank and must sign in again.
        // The session dir may already exist from an earlier run: the agents volume is
        // mounted and seq restarts at 1 every boot. Testing "does not exist" therefore
        // skipped seeding for every session whose number had been used before - which
        // is all of them after the first restart. Seed when the directory is EMPTY
        // instead, which is the condition that actually means "a new session".
        const char *seed = getenv("B3D_AGENT_SEED");
        if (seed && *seed) {
            bool fresh = true;
            DIR *d = opendir(dir);
            if (d) {
                while (struct dirent *e = readdir(d)) {
                    if (e->d_name[0] != '.') { fresh = false; break; }
                }
                closedir(d);
            }
            if (fresh) {
                mkdir(dir, 0700);
                // Seed by copying the file contents rather than shelling out to
                // "cp -a". Two reasons, both measured:
                //
                // 1. rc=-1 was being logged for about a third of sessions (36 of 95 in one
                //    log). system() returns -1 when it cannot fork a shell at all, which is
                //    what happens when several sessions are created at once - so the failure
                //    was in spawning the helper, not in the copy.
                // 2. The preseed directory holds exactly one 768-byte file
                //    (BambuNetworkEngine.conf), so a recursive copy buys nothing.
                // Copying the bytes directly removes the fork, the shell and the -1 path.
                std::string err;
                bool copied = true;
                DIR *sd = opendir(seed);
                if (!sd) {
                    copied = false; err = "cannot open seed dir";
                } else {
                    while (struct dirent *e = readdir(sd)) {
                        if (e->d_name[0] == '.') continue;
                        std::string src = std::string(seed) + "/" + e->d_name;
                        std::string dst = std::string(dir) + "/" + e->d_name;
                        struct stat st;
                        if (stat(src.c_str(), &st) != 0 || !S_ISREG(st.st_mode)) continue;
                        std::ifstream in(src, std::ios::binary);
                        std::ofstream out(dst, std::ios::binary | std::ios::trunc);
                        if (!in || !out) { copied = false; err = "open failed for " + std::string(e->d_name); break; }
                        out << in.rdbuf();
                        if (!out) { copied = false; err = "write failed for " + std::string(e->d_name); break; }
                        chmod(dst.c_str(), st.st_mode & 0777);
                    }
                    closedir(sd);
                }
                LOG("session %d seeded from %s (%s)", seq, seed,
                    copied ? "ok" : err.c_str());
            } else {
                LOG("session %d not seeded: %s already has content", seq, dir);
            }
        }
        pid_t p = fork();
        if (p == 0) {
            close(ls);
            int rc = run_session(fd, so_path, std::string(dir));
            close(fd);
            _exit(rc);
        }
        close(fd);
    }
    return 0;
}
