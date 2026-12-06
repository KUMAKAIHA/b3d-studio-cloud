// Which optional symbols does the plugin actually export, and do other
// HTTP-backed calls fail the same way get_my_token does?
#include <dlfcn.h>
#include <stdio.h>

int main(int argc, char** argv) {
    void* h = dlopen(argv[1], RTLD_LAZY | RTLD_LOCAL);
    if (!h) { printf("dlopen fail: %s\n", dlerror()); return 1; }
    const char* names[] = {
        "ft_abi_version", "ft_free", "ft_job_result_destroy", "ft_job_msg_destroy",
        "ft_tunnel_create", "ft_tunnel_start_connect", "ft_job_create",
        "bambu_network_get_my_token", "bambu_network_get_my_profile",
        "bambu_network_build_login_info", "bambu_network_get_user_info",
        "bambu_network_request_bind_ticket", "bambu_network_get_user_print_info",
        "bambu_network_check_cert", "bambu_network_update_cert",
        "bambu_network_set_extra_http_header", "bambu_network_get_subtask_info",
        NULL
    };
    for (int i = 0; names[i]; ++i)
        printf("%-40s %s\n", names[i], dlsym(h, names[i]) ? "YES" : "--");
    void* p = dlsym(h, "ft_abi_version");
    if (p) printf("ft_abi_version() = %d\n", ((int(*)(void))p)());
    return 0;
}
