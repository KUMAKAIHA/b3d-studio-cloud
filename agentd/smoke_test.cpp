// Prove the official closed-source plugin loads headless and create_agent()
// is genuinely multi-instance (one agent handle per end user).
// All output goes to stderr unbuffered so a crash still shows the last step.
#include "plugin_abi.hpp"
#include <dlfcn.h>
#include <cstdio>
#include <cstdarg>
#include <string>
#include <vector>
#include <thread>
#include <chrono>
#include <sys/stat.h>

using namespace bbabi;

static void step(const char* fmt, ...) {
    va_list ap; va_start(ap, fmt);
    vfprintf(stderr, fmt, ap);
    va_end(ap);
    fputc('\n', stderr);
    fflush(stderr);
}

int main(int argc, char** argv) {
    const char* so = (argc > 1) ? argv[1] : "./libbambu_networking.so";
    const char* base = (argc > 2) ? argv[2] : "/tmp/b3dagents";

    step("== 1. dlopen ==");
    void* h = dlopen(so, RTLD_LAZY | RTLD_LOCAL);
    if (!h) { step("FAIL dlopen: %s", dlerror()); return 1; }
    step("   OK h=%p", h);

    auto get_version   = (func_get_version)      dlsym(h, "bambu_network_get_version");
    auto create_agent  = (func_create_agent)     dlsym(h, "bambu_network_create_agent");
    auto destroy_agent = (func_destroy_agent)    dlsym(h, "bambu_network_destroy_agent");
    auto set_config    = (func_set_config_dir)   dlsym(h, "bambu_network_set_config_dir");
    auto set_country   = (func_set_country_code) dlsym(h, "bambu_network_set_country_code");
    auto init_log      = (func_init_log)         dlsym(h, "bambu_network_init_log");
    auto start         = (func_start)            dlsym(h, "bambu_network_start");
    auto is_login      = (func_is_user_login)    dlsym(h, "bambu_network_is_user_login");
    auto build_login   = (func_build_login_cmd)  dlsym(h, "bambu_network_build_login_cmd");
    auto get_host      = (func_get_bambulab_host)dlsym(h, "bambu_network_get_bambulab_host");

    step("== 2. resolve: ver=%p create=%p destroy=%p start=%p is_login=%p",
         (void*)get_version, (void*)create_agent, (void*)destroy_agent,
         (void*)start, (void*)is_login);
    if (!create_agent) { step("FAIL: create_agent missing"); return 1; }

    if (get_version) {
        step("== 3. get_version ==");
        std::string v = get_version();
        step("   version='%s'", v.c_str());
    }

    step("== 4. create 3 agents (multi-instance probe) ==");
    std::vector<void*> ag;
    for (int i = 1; i <= 3; ++i) {
        char dir[512];
        snprintf(dir, sizeof dir, "%s/u%d/log", base, i);
        std::string logdir(dir);
        void* a = create_agent(logdir);
        step("   agent[%d] = %p", i, a);
        ag.push_back(a);
    }
    int pairs = 0, distinct = 0;
    for (size_t i = 0; i < ag.size(); ++i)
        for (size_t j = i + 1; j < ag.size(); ++j) {
            ++pairs;
            if (ag[i] && ag[j] && ag[i] != ag[j]) ++distinct;
        }
    step("   distinct pairs %d/%d -> %s", distinct, pairs,
         (distinct == pairs && pairs > 0) ? "MULTI-INSTANCE OK" : "SINGLE-INSTANCE");

    for (size_t i = 0; i < ag.size(); ++i) {
        if (!ag[i]) continue;
        int n = (int)i + 1;
        char dir[512]; snprintf(dir, sizeof dir, "%s/u%d", base, n);
        mkdir(dir, 0700);
        step("== 5.%d configure agent %d ==", n, n);
        if (set_config)  step("   set_config_dir -> %d", set_config(ag[i], std::string(dir)));
        if (set_country) step("   set_country_code(CN) -> %d", set_country(ag[i], std::string("CN")));
        if (init_log)    step("   init_log -> %d", init_log(ag[i]));
        if (start)       step("   start -> %d", start(ag[i]));
    }

    step("== 6. wait 3s for network threads ==");
    std::this_thread::sleep_for(std::chrono::seconds(3));

    for (size_t i = 0; i < ag.size(); ++i) {
        if (!ag[i]) continue;
        int n = (int)i + 1;
        step("== 7.%d query agent %d ==", n, n);
        if (is_login) step("   is_user_login -> %d", (int)is_login(ag[i]));
        if (get_host) step("   host -> '%s'", get_host(ag[i]).c_str());
        if (build_login) {
            std::string cmd = build_login(ag[i]);
            step("   build_login_cmd %zu bytes: %.300s", cmd.size(), cmd.c_str());
        }
    }

    for (size_t i = 0; i < ag.size(); ++i)
        if (ag[i] && destroy_agent) { step("== 8. destroy %zu ==", i + 1); destroy_agent(ag[i]); }

    step("== DONE ==");
    return 0;
}
