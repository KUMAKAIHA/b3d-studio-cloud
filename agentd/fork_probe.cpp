// Probe: is fork()+COW the memory-efficient way to give each end user their own
// Bambu account, given create_agent() is a process-wide singleton?
// Parent dlopens the 64MB plugin ONCE, then forks N children; each child gets
// its own address space (own singleton state) sharing read-only pages via COW.
#include "plugin_abi.hpp"
#include <dlfcn.h>
#include <cstdio>
#include <cstdarg>
#include <cstring>
#include <string>
#include <vector>
#include <thread>
#include <chrono>
#include <unistd.h>
#include <sys/wait.h>
#include <sys/stat.h>
#include <sys/resource.h>

using namespace bbabi;

static void step(const char* fmt, ...) {
    va_list ap; va_start(ap, fmt);
    vfprintf(stderr, fmt, ap);
    va_end(ap); fputc('\n', stderr); fflush(stderr);
}

static long rss_kb() {
    FILE* f = fopen("/proc/self/status", "r");
    if (!f) return -1;
    char line[256]; long v = -1;
    while (fgets(line, sizeof line, f)) {
        if (strncmp(line, "VmRSS:", 6) == 0) { sscanf(line + 6, "%ld", &v); break; }
    }
    fclose(f); return v;
}

int main(int argc, char** argv) {
    const char* so   = (argc > 1) ? argv[1] : "./libbambu_networking.so";
    const char* base = (argc > 2) ? argv[2] : "/tmp/b3dfork";
    int nkids        = (argc > 3) ? atoi(argv[3]) : 3;

    step("== parent dlopen (once, shared by all children via COW) ==");
    void* h = dlopen(so, RTLD_LAZY | RTLD_LOCAL);
    if (!h) { step("FAIL dlopen: %s", dlerror()); return 1; }
    step("   OK, parent RSS=%ld KB", rss_kb());

    auto get_version  = (func_get_version)      dlsym(h, "bambu_network_get_version");
    auto create_agent = (func_create_agent)     dlsym(h, "bambu_network_create_agent");
    auto set_config   = (func_set_config_dir)   dlsym(h, "bambu_network_set_config_dir");
    auto set_country  = (func_set_country_code) dlsym(h, "bambu_network_set_country_code");
    auto init_log     = (func_init_log)         dlsym(h, "bambu_network_init_log");
    auto start        = (func_start)            dlsym(h, "bambu_network_start");
    auto is_login     = (func_is_user_login)    dlsym(h, "bambu_network_is_user_login");
    auto get_host     = (func_get_bambulab_host)dlsym(h, "bambu_network_get_bambulab_host");
    auto get_uid      = (func_get_user_id)      dlsym(h, "bambu_network_get_user_id");
    auto destroy      = (func_destroy_agent)    dlsym(h, "bambu_network_destroy_agent");

    step("== parent version '%s' ==", get_version ? get_version().c_str() : "?");

    long parent_rss = rss_kb();

    step("== fork %d children ==", nkids);
    std::vector<pid_t> kids;
    for (int i = 1; i <= nkids; ++i) {
        pid_t p = fork();
        if (p == 0) {
            // ---- child ----
            char dir[512]; snprintf(dir, sizeof dir, "%s/u%d", base, i);
            mkdir(dir, 0700);
            char logdir[600]; snprintf(logdir, sizeof logdir, "%s/log", dir);

            void* a = create_agent ? create_agent(std::string(logdir)) : nullptr;
            if (set_config)  set_config(a, std::string(dir));
            if (set_country) set_country(a, std::string("CN"));
            if (init_log)    init_log(a);
            if (start)       start(a);
            std::this_thread::sleep_for(std::chrono::seconds(2));

            step("   [child %d pid=%d] agent=%p login=%d host='%s' rss=%ld KB",
                 i, (int)getpid(), a,
                 is_login ? (int)is_login(a) : -1,
                 get_host ? get_host(a).c_str() : "?",
                 rss_kb());
            if (destroy) destroy(a);
            _exit(0);
        }
        kids.push_back(p);
    }
    for (pid_t p : kids) { int st = 0; waitpid(p, &st, 0); }
    step("== parent RSS after %ld KB (was %ld) -> per-child COW cost ~%ld KB ==",
         rss_kb(), parent_rss, (rss_kb() - parent_rss) / (nkids ? nkids : 1));
    step("== DONE ==");
    return 0;
}
