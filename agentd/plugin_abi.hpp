// Minimal ABI surface of Bambu Lab's closed-source libbambu_networking.so.
// Only the symbols needed by the agent host are declared here.
// The real definitions live in BambuStudio src/slic3r/Utils/bambu_networking.hpp.
#pragma once
#include <string>
#include <functional>
#include <map>
#include <vector>
#include <cstdint>

namespace bbabi {

constexpr int NET_OK = 0;

struct detectResult {
    std::string result_msg, command, dev_id, model_id, dev_name, version, bind_state, connect_type;
};

struct PrintParams {
    std::string dev_id, task_name, project_name, preset_name, filename, config_filename;
    int plate_index = 0;
    std::string ftp_folder, ftp_file, ftp_file_md5, nozzle_mapping, ams_mapping, ams_mapping2,
                ams_mapping_info, nozzles_info, connection_type, comments;
    int origin_profile_id = 0, stl_design_id = 0;
    std::string origin_model_id, print_type, dst_file, dev_name;
    std::string dev_ip;
    bool use_ssl_for_ftp = false, use_ssl_for_mqtt = false;
    std::string username, password;
    bool task_bed_leveling = false, task_flow_cali = false, task_vibration_cali = false;
    bool task_layer_inspect = false, task_record_timelapse = false, task_timelapse_use_internal = false;
    bool task_use_ams = false;
    std::string task_bed_type, extra_options;
    int auto_bed_leveling = 0, auto_flow_cali = 0, auto_offset_cali = 0, extruder_cali_manual_mode = -1;
    bool task_ext_change_assist = false, try_emmc_print = false;
    std::string svc_context, slicer_uid, queue_plate_id;
};

using OnUserLoginFn        = std::function<void(int online_login, bool login)>;
using OnPrinterConnectedFn = std::function<void(std::string topic_str)>;
using OnLocalConnectedFn   = std::function<void(int status, std::string dev_id, std::string msg)>;
using OnServerConnectedFn  = std::function<void(int return_code, int reason_code)>;
using OnMessageFn          = std::function<void(std::string dev_id, std::string msg)>;
using OnHttpErrorFn        = std::function<void(unsigned http_code, std::string http_body)>;
using GetCountryCodeFn     = std::function<std::string()>;
using GetSubscribeFailureFn= std::function<void(std::string topic)>;
using OnUpdateStatusFn     = std::function<void(int status, int code, std::string msg)>;
using WasCancelledFn       = std::function<bool()>;
using OnWaitFn             = std::function<bool(int status, std::string job_info)>;
using OnMsgArrivedFn       = std::function<void(std::string dev_info_json_str)>;
using QueueOnMainFn        = std::function<void(std::function<void()>)>;
using ProgressFn           = std::function<void(int progress)>;
using OnServerErrFn        = std::function<void(std::string url, int status)>;

using func_get_version       = std::string (*)(void);
using func_create_agent      = void* (*)(std::string log_dir);
using func_destroy_agent     = int (*)(void*);
using func_init_log          = int (*)(void*);
using func_set_config_dir    = int (*)(void*, std::string);
using func_set_cert_file     = int (*)(void*, std::string, std::string);
using func_set_country_code  = int (*)(void*, std::string);
using func_start             = int (*)(void*);
using func_is_user_login     = bool (*)(void*);
using func_build_login_cmd   = std::string (*)(void*);
using func_build_logout_cmd  = std::string (*)(void*);
using func_connect_server    = int (*)(void*);
using func_is_server_connected = bool (*)(void*);
using func_get_user_id       = std::string (*)(void*);
using func_get_user_name     = std::string (*)(void*);
using func_get_user_avatar   = std::string (*)(void*);
using func_get_user_nickanme = std::string (*)(void*);
using func_user_logout       = int (*)(void*, bool);
using func_change_user       = int (*)(void*, std::string);
using func_start_discovery   = bool (*)(void*, bool, bool);
using func_send_message      = int (*)(void*, std::string, std::string, int, int);
using func_connect_printer   = int (*)(void*, std::string, std::string, std::string, std::string, bool);
using func_disconnect_printer= int (*)(void*);
using func_get_bambulab_host = std::string (*)(void*);
using func_set_on_message_fn = int (*)(void*, OnMessageFn);
using func_set_on_user_login_fn = int (*)(void*, OnUserLoginFn);
using func_set_on_server_connected_fn = int (*)(void*, OnServerConnectedFn);
using func_set_on_local_connect_fn = int (*)(void*, OnLocalConnectedFn);
using func_set_on_local_message_fn = int (*)(void*, OnMessageFn);
using func_set_on_ssdp_msg_fn = int (*)(void*, OnMsgArrivedFn);
using func_set_queue_on_main_fn = int (*)(void*, QueueOnMainFn);
using func_set_get_country_code_fn = int (*)(void*, GetCountryCodeFn);
using func_set_on_http_error_fn = int (*)(void*, OnHttpErrorFn);
using func_set_on_subscribe_failure_fn = int (*)(void*, GetSubscribeFailureFn);
using func_set_server_callback = int (*)(void*, OnServerErrFn);
using func_install_device_cert = void (*)(void*, std::string, bool);
using func_check_cert = int (*)(void*);
using func_get_user_presets = int (*)(void*, std::map<std::string, std::map<std::string, std::string>>*);

}  // namespace bbabi
