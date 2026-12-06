#include <dlfcn.h>
#include <stdio.h>
int main(int argc, char** argv) {
    const char* so = argv[1];
    fprintf(stderr, "[probe] about to dlopen %s\n", so);
    fflush(stderr);
    void* h = dlopen(so, RTLD_NOW | RTLD_LOCAL);
    fprintf(stderr, "[probe] dlopen returned %p\n", h);
    if (!h) { fprintf(stderr, "[probe] err: %s\n", dlerror()); return 1; }
    const char* names[] = {
        "bambu_network_get_version", "bambu_network_create_agent",
        "bambu_network_destroy_agent", "bambu_network_start",
        "bambu_network_is_user_login", NULL
    };
    for (int i = 0; names[i]; ++i) {
        void* p = dlsym(h, names[i]);
        fprintf(stderr, "[probe] dlsym %-32s -> %p\n", names[i], p);
    }
    fflush(stderr);
    return 0;
}
