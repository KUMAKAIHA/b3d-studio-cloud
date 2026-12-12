#!/usr/bin/env python3
"""Patch CMakeLists to include b3d-cloud.js as a pre-js AND a LINK_DEPENDS.

Avoid $ interpolation entirely: match on the tail of the path instead of the
full CMAKE_CURRENT_SOURCE_DIR expression, so no shell heredoc can mangle it.
"""
import sys, tempfile, shutil, pathlib, re

src = sys.argv[1]
dry = "--dry-run" in sys.argv
# Read the real file. An earlier version copied it to /tmp and edited the copy,
# then reported ALL-PASS while the original stayed untouched - the workflow's
# follow-up grep then failed with 0 matches. Never edit a copy and call it done.
target = pathlib.Path(src)
s = target.read_text()

LINK_JS_TAIL = "printer-link/lan-printer-link.js"
NEW_JS_TAIL  = "printer-link/b3d-cloud.js"

# The upstream reference deployment (slicers.boolean3d.com/bambu/2.09.02.62-24/) does
# not ship a printer link at all: its /printer-link/lan-printer-link.js is 404, and
# because B3DHelper.line() is never called, its "Connect your printer" box with the
# third-party helper download never appears. Its bambustudio.js still CONTAINS that
# code - it simply is never driven.
#
# That is the cleanest fix for the same symptom here, and it does not require patching
# upstream files: drop the printer link from the pre-js list entirely. The cloud bridge
# is injected separately and does not depend on it.
# KEEP the printer link and ADD the cloud bridge after it. This is what the tree that
# produced the only bundle known to render 37 canvases does (/opt/b3dwork/browser-build/
# CMakeLists.txt line 612):
#
#   "...lan-printer-link.js "SHELL:--pre-js .../b3d-cloud.js"" "SHELL:--pre-js .../script-door.js"
#
# The earlier setting here was True ("replace the link"), which produced
#
#   "...lan-printer-link.js" "SHELL:--pre-js .../script-door.js"
#
# a different em++ argument list - and every bundle built that way stops at 2 canvases
# with a runtime signature mismatch. The two CMakeLists differ by exactly this line.
DROP_LINK = False

def report(name, ok, detail=""):
    print(("PASS  " if ok else "FAIL  ") + name + ((" :: " + detail) if detail else ""))
    return ok

ok = True
if NEW_JS_TAIL in s:
    ok &= report("already patched", True)
else:
    # 1. --pre-js : append a new argument AFTER the whole lan-printer-link one,
    #    INCLUDING its closing quote. The first version stopped matching at the file
    #    name, so the insertion landed before the existing closing quote and produced
    #    ... lan-printer-link.js""SHELL:--pre-js ... - two adjacent quotes that broke
    #    em++ argument parsing. The build then failed at link time with
    #    "FAILED: bambustudio.html", while the step still reported success because the
    #    whole build was piped into tail. Both halves of that are fixed now.
    pat = re.compile(r"(--pre-js [^\s\"]*" + re.escape(LINK_JS_TAIL) + r"\")")
    m = pat.search(s)
    if m:
        if DROP_LINK:
            # Replace the printer link with the cloud bridge, keeping the surrounding
            # quoting intact. The link is what drives B3DHelper.line(), so removing it
            # is what stops the third-party download box - the same thing the upstream
            # reference deployment does by simply not shipping the file.
            # Keep the ORIGINAL surrounding quote. The regex captures the closing
            # quote as part of the match, so a naive slice drops it and em++ receives
            #     --pre-js ${...}/b3d-cloud.js"      (opening quote missing)
            # which CMake reports as
            #     Parse error. Function missing ending ")". Unterminated string
            # and the whole build dies at configure time, 78 minutes in.
            m2 = m.group(1)
            quoted = m2.endswith(chr(34))
            body = m2[:-1] if quoted else m2
            new_arg = body[:body.rindex("/") + 1] + "b3d-cloud.js"
            s = s[:m.start()] + new_arg + (chr(34) if quoted else "") + s[m.end():]
            ok &= report("printer link replaced by cloud bridge", True, new_arg)
        else:
            s = s[:m.end()] + " \"SHELL:--pre-js ${CMAKE_CURRENT_SOURCE_DIR}/" + NEW_JS_TAIL + "\"" + s[m.end():]
            ok &= report("pre-js injected", True)
    else:
        ok &= report("pre-js injection", False, "lan-printer-link.js not found")

    # 2. LINK_DEPENDS : same tail appears in the DEPENDS list. With DROP_LINK the link
    #    is replaced there too, so the link file is neither compiled in nor a dependency.
    if "LINK_DEPENDS" in s:
        if DROP_LINK:
            s2 = s.replace("\"${CMAKE_CURRENT_SOURCE_DIR}/" + LINK_JS_TAIL + "\"",
                           "\"${CMAKE_CURRENT_SOURCE_DIR}/" + NEW_JS_TAIL + "\"", 1)
            what = "LINK_DEPENDS replaced"
        else:
            s2 = s.replace("\"${CMAKE_CURRENT_SOURCE_DIR}/" + LINK_JS_TAIL + "\"",
                           "\"${CMAKE_CURRENT_SOURCE_DIR}/" + LINK_JS_TAIL + "\" \"${CMAKE_CURRENT_SOURCE_DIR}/" + NEW_JS_TAIL + "\"", 1)
            what = "LINK_DEPENDS injected"
        if s2 != s:
            s = s2
            ok &= report(what, True)
        else:
            ok &= report(what, False, "dep entry not matched")
    else:
        ok &= report("LINK_DEPENDS present", False)

# 3. EXPORTED_FUNCTIONS: the cloud entry points must be named here or the linker drops
#    them. They are only reachable through the dlsym table (address-of into a map), which
#    the linker cannot see as a use, so without this they are dead-code-eliminated and the
#    wasm ends up with no way to reach agentd - measured: a build with the twelve functions
#    present in the source shipped a wasm containing none of them, and the packager still
#    went green because nothing checks for them.
if "--sEXPORTED_FUNCTIONS" in s or "-sEXPORTED_FUNCTIONS=" in s:
    # Only the entry points that are actually in the dlsym table. _b3d_cloud_user_logout is
    # deliberately absent on both sides: exporting it kept the symbol reachable from the
    # page even after it was removed from the table, and the whole reason it was removed is
    # that letting the app reach it ends the seeded session at startup (is_login 1 -> 0).
    # An exported symbol that nothing should call is not harmless, it is a live handle.
    CLOUD_EXPORTS = [
        "_b3d_cloud_login", "_b3d_cloud_user_id", "_b3d_cloud_host",
        "_b3d_cloud_version", "_b3d_cloud_srv_connected", "_b3d_cloud_connect_server",
        "_b3d_cloud_refresh", "_b3d_cloud_login_cmd", "_b3d_cloud_login_info",
        "_b3d_cloud_change_user", "_b3d_cloud_user_name",
        "_b3d_cloud_start_subscribe", "_b3d_cloud_stop_subscribe",
        "_b3d_cloud_add_subscribe", "_b3d_cloud_del_subscribe",
        "_b3d_cloud_send_message", "_b3d_cloud_enable_multi_machine",
        "_b3d_cloud_user_print_info", "_b3d_cloud_user_tasks", "_b3d_cloud_ping_bind",
        "_b3d_cloud_bind", "_b3d_cloud_unbind", "_b3d_cloud_get_user_info",
        "_b3d_cloud_user_avatar", "_b3d_cloud_user_nickname", "_b3d_cloud_user_selected_machine",
        "_b3d_cloud_get_printer_firmware", "_b3d_cloud_get_model_mall_home_url",
        "_b3d_cloud_studio_info_url", "_b3d_cloud_get_filament_config",
        # _b3d_cloud_get_mw_user_preference is deliberately NOT here. Its definition takes
        # std::function<void(std::string)> by value, which cannot have C linkage, so it emits a
        # mangled C++ symbol with internal linkage (nm shows a lowercase 't'). Listing it in
        # EXPORTED_FUNCTIONS makes wasm-ld look for an unadorned _b3d_cloud_get_mw_user_preference
        # that does not exist, and the whole link fails - which is what killed the 66-export builds.
        # It is reached through the host's dlsym table (agentd), never through a wasm export.
        "_b3d_cloud_sync_slot_mappings",
        "_b3d_cloud_put_rating_picture_oss", "_b3d_cloud_get_oss_config",
        "_b3d_cloud_create_filament_spool", "_b3d_cloud_update_filament_spool",
        "_b3d_cloud_get_slice_info",
        "_b3d_cloud_get_user_presets",
        "_b3d_cloud_update_print_queue_project", "_b3d_cloud_sort_print_queue_project",
        "_b3d_cloud_delete_unavailable_print_queue_plates",
        "_b3d_cloud_download_print_queue_config",
        "_b3d_cloud_update_print_queue_plate", "_b3d_cloud_sort_print_queue_plate",
        "_b3d_cloud_delete_print_queue_plate", "_b3d_cloud_extract_print_queue_plate",
        "_b3d_cloud_get_print_queue_model_profile",
        "_b3d_cloud_get_model_publish_url", "_b3d_cloud_request_bind_ticket",
        "_b3d_cloud_delete_setting", "_b3d_cloud_get_model_mall_detail_url",
        "_b3d_cloud_get_soft_match_pending", "_b3d_cloud_post_device_region",
        "_b3d_cloud_track_remove_files", "_b3d_cloud_get_child_registration_key",
        "_b3d_cloud_get_subtask_info",
        "_b3d_cloud_get_print_queue_projects", "_b3d_cloud_delete_print_queue_project",
        "_b3d_cloud_get_filament_spools",
        "_b3d_cloud_set_user_selected_machine",
        "_b3d_cloud_report_consent", "_b3d_cloud_get_my_message",
        "_b3d_cloud_check_user_task_report",
        "_b3d_cloud_query_bind_status", "_b3d_cloud_modify_printer_name",
        "_b3d_cloud_task_plate_index",
    ]
    missing = [e for e in CLOUD_EXPORTS if e not in s]
    if not missing:
        ok &= report("cloud entry points exported", True)
    else:
        pat = re.compile(r"(-sEXPORTED_FUNCTIONS=)([^\"\n]*)")
        m3 = pat.search(s)
        if m3:
            s = s[:m3.end(2)] + "," + ",".join(missing) + s[m3.end(2):]
            ok &= report("cloud entry points exported", True, ",".join(missing))
        else:
            ok &= report("cloud entry points exported", False, "EXPORTED_FUNCTIONS not matched")
else:
    ok &= report("EXPORTED_FUNCTIONS present", False)

d = s
ok &= report("b3d-cloud.js appears", NEW_JS_TAIL in d, str(d.count(NEW_JS_TAIL)) + "x")
head = d.split("--wrap=dlopen")[0]
ok &= report("pre-js before wrap flags", NEW_JS_TAIL in head)
dep_line = "".join(l for l in d.splitlines() if "LINK_DEPENDS" in l or NEW_JS_TAIL in l)
ok &= report("LINK_DEPENDS mentions it", NEW_JS_TAIL in dep_line)
if DROP_LINK:
    # The whole point: the printer link must be gone from the pre-js list, because that
    # list is what pulls in B3DHelper.line() and with it the third-party download box.
    prejs_line = "".join(l for l in d.splitlines() if "--pre-js" in l and "printer-link" in l)
    ok &= report("printer link removed from pre-js", LINK_JS_TAIL not in d,
                 "still present" if LINK_JS_TAIL in d else "gone")

# Write back only when something actually changed and everything passed.
if not ok:
    print()
    print("RESULT: HAS-FAILURES (file left untouched)")
    sys.exit(1)

d = s
if not dry:
    target.write_text(d)
    # Read it back: a patch that cannot be observed on disk did not happen.
    back = target.read_text()
    if NEW_JS_TAIL not in back:
        print()
        print("RESULT: WRITE-VERIFY-FAILED")
        sys.exit(1)
    print("wrote %d bytes to %s" % (len(back), target))

print()
# The checks above accumulate into ok, and this line used to print ALL-PASS and
# exit 0 regardless of it. That made every ALL-PASS in the logs meaningless: the
# script could fail every check and still report success, and CI would carry on to a
# build that failed much later with a confusing link error. That is exactly what
# happened in milestone 125 - the message said ALL-PASS while the injected
# arguments were malformed.
if ok:
    print("RESULT: ALL-PASS")
    sys.exit(0)
print("RESULT: FAILED - at least one check did not pass")
sys.exit(1)