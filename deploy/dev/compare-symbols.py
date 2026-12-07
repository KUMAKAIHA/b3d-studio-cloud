import re, json, sys

stub = open('C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dcloud/wasm-bridge/lan_printer_agent.cpp').read()
stub_names = set(re.findall(r'bambu_network_[a-z0-9_]+', stub))

# the 84 the app complained about, captured from the last verdict run
missing_csv = '''bambu_network_connect_server
bambu_network_refresh_connection
bambu_network_start_subscribe
bambu_network_stop_subscribe
bambu_network_add_subscribe
bambu_network_del_subscribe
bambu_network_enable_multi_machine
bambu_network_send_message
bambu_network_change_user
bambu_network_user_logout'''
missing_known = set(m.strip() for m in missing_csv.strip().splitlines() if m.strip())

print('stub exports bambu_network_*   :', len(stub_names))
print('app complained about (recorded):', len(missing_known))
print()
covered = missing_known & stub_names
not_covered = missing_known - stub_names
print('of the recorded missing ones, the stub already has:', len(covered))
for n in sorted(covered): print('   HAVE ', n)
print()
print('still absent from the stub:', len(not_covered))
for n in sorted(not_covered): print('   NEED ', n)

print()
print('sample of stub names:')
for n in sorted(stub_names)[:12]: print('   ', n)