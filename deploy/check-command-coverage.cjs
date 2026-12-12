#!/usr/bin/env node
/* Verify every wasm cloud export has an agentd command behind it.
 *
 * The export list (EXPORTED_FUNCTIONS) is only the JS-facing surface: a symbol exists in the wasm.
 * What makes it DO something is agentd's dispatch table, which forwards the call through dlopen into
 * the closed plugin. A bundle can therefore pass every browser check while a command silently does
 * nothing - the export exists, the page calls it, and agentd has no case for it.
 *
 * This pairs the two lists through an explicit mapping (the names genuinely differ: wasm says
 * sync_slot_mappings, agentd says sync_slots) and fails if any export has no command.
 */
const fs = require('fs');
const path = require('path');
const ROOT = path.resolve(__dirname, '..');

const MAP = {
  login:'login_info', user_id:'user_id', host:'host', version:'version',
  srv_connected:'server_connected', connect_server:'connect_server', refresh:'refresh_connection',
  login_cmd:'login_cmd', login_info:'login_info', change_user:'change_user', user_name:'user_name',
  start_subscribe:'start_subscribe', stop_subscribe:'stop_subscribe', add_subscribe:'add_subscribe',
  del_subscribe:'del_subscribe', send_message:'send_message', enable_multi_machine:'multi_machine',
  user_print_info:'print_info', user_tasks:'user_tasks', ping_bind:'ping_bind', bind:'bind',
  unbind:'unbind', get_user_info:'user_info', user_avatar:'user_avatar', user_nickname:'user_nickname',
  user_selected_machine:'selected_machine', get_printer_firmware:'printer_firmware',
  get_model_mall_home_url:'mall_home_url', studio_info_url:'studio_info_url',
  get_filament_config:'filament_config', sync_slot_mappings:'sync_slots',
  put_rating_picture_oss:'rating_picture_oss', get_oss_config:'oss_config',
  create_filament_spool:'filament_create', update_filament_spool:'filament_update',
  get_slice_info:'slice_info', get_user_presets:'user_presets',
  update_print_queue_project:'project_update', sort_print_queue_project:'project_sort',
  delete_unavailable_print_queue_plates:'unavailable_plates_delete',
  download_print_queue_config:'queue_config_download', update_print_queue_plate:'plate_update',
  sort_print_queue_plate:'plate_sort', delete_print_queue_plate:'plate_delete',
  extract_print_queue_plate:'plate_extract', get_print_queue_model_profile:'model_profile',
  get_model_publish_url:'publish_url', request_bind_ticket:'bind_ticket', delete_setting:'delete_setting',
  get_model_mall_detail_url:'mall_detail_url', get_soft_match_pending:'soft_match_pending',
  post_device_region:'device_region', track_remove_files:'track_remove_files',
  get_child_registration_key:'child_reg_key', get_subtask_info:'subtask_info',
  get_print_queue_projects:'queue_projects', delete_print_queue_project:'queue_delete_project',
  get_filament_spools:'filament_spools', set_user_selected_machine:'select_machine',
  report_consent:'report_consent', get_my_message:'my_message', check_user_task_report:'task_report',
  query_bind_status:'query_bind', modify_printer_name:'rename_printer', task_plate_index:'task_plate_index',
};

const patch = fs.readFileSync(path.join(ROOT, 'deploy/cmake-sync-patch.py'), 'utf8');
const m = patch.match(/CLOUD_EXPORTS\s*=\s*\[([\s\S]*?)\]/);
const body = (m ? m[1] : '').replace(/#[^\n]*/g, '');
const exportsList = [...body.matchAll(/"_b3d_cloud_([a-z_]+)"/g)].map(x => x[1]);

const agentd = fs.readFileSync(path.join(ROOT, 'agentd/src/agentd.cpp'), 'utf8');
const cmds = new Set([...agentd.matchAll(/cmd\s*==\s*"([a-z_0-9]+)"/g)].map(x => x[1]));

const noCommand = [];
const noMapping = [];
for (const e of exportsList) {
  const cmd = MAP[e];
  if (!cmd) { noMapping.push(e); continue; }
  if (!cmds.has(cmd)) noCommand.push(e + ' -> ' + cmd);
}
console.log('exports: ' + exportsList.length + ' | agentd commands: ' + cmds.size);
if (noMapping.length) {
  console.log('exports with no mapping entry (add one):');
  noMapping.forEach(x => console.log('  ' + x));
}
if (noCommand.length) {
  console.error('exports whose mapped agentd command does not exist:');
  noCommand.forEach(x => console.error('  ' + x));
}
if (noMapping.length || noCommand.length) process.exit(1);
console.log('every export has an agentd command behind it');