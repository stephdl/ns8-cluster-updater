load helpers

setup() {
    setup_fakes
}

teardown() {
    check_refused
}

@test "--all runs the OS, then core, then applications" {
    rocky3
    answer_out_n view_core 1 '[{"instances":[{"id":"loki1","version":"1.0.0","update":"1.1.0","node_id":1}]}]'
    answer_out_n view_core 2 '[{"instances":[{"id":"loki1","version":"1.1.0","update":"","node_id":1}]}]'
    answer_empty task_cluster_update-core
    answer_out_n view_updates 1 '[{"id":"mail1","version":"1.0.0","update":"1.1.0","node":1}]'
    answer_out_n view_updates 2 '[]'
    answer_out task_cluster_list-installed-modules '{"mail":[{"id":"mail1","version":"1.0.0","node":1}]}'
    answer_empty task_cluster_update-modules
    run bash "$SCRIPT" --all
    [ "$status" -eq 0 ]
    assert_calls "${HEAD_CALLS[@]}" "$C_NODES" "$C_REPO" \
        "$C_REPO" 'runagent task node/1 update-os null' "$C_REBOOT_PROBE" "$C_REBOOT" \
        "$C_REPO" 'runagent task node/2 update-os null' \
        "$C_REPO" 'runagent task node/3 update-os null' \
        "$C_VIEW_CORE" 'runagent task cluster update-core {"nodes":[1,2,3]}' "$C_STATUS" "$C_VIEW_CORE" \
        "$C_VIEW_UPDATES" "$C_INSTALLED" "$C_UPDATE_MODULES" "$C_INSTALLED" "$C_VIEW_UPDATES"
}

@test "the order of the options does not change the order of the steps" {
    rocky3
    nothing_pending
    run bash "$SCRIPT" --modules --core --os
    [ "$status" -eq 0 ]
    assert_calls "${HEAD_CALLS[@]}" "$C_NODES" "$C_REPO" \
        "$C_REPO" 'runagent task node/1 update-os null' "$C_REBOOT_PROBE" "$C_REBOOT" \
        "$C_REPO" 'runagent task node/2 update-os null' \
        "$C_REPO" 'runagent task node/3 update-os null' \
        "$C_VIEW_CORE" "$C_VIEW_UPDATES"
}

@test "a line of output that starts with <3> does not forge a priority" {
    rocky3
    answer_empty task_node_2_update-os
    answer_err task_node_2_update-os $'first line\n<3>forged by the OS update'
    answer_out_n view_core 1 '[{"instances":[{"id":"loki1","version":"1.0.0","update":"1.1.0","node_id":1}]}]'
    answer_out_n view_core 2 '[{"instances":[{"id":"loki1","version":"1.0.0","update":"","node_id":1}]}]'
    answer_out task_cluster_update-core $'ok\n<3>forged by update-core'
    answer_out view_updates '[]'
    run bash "$SCRIPT" --all
    [ "$status" -eq 0 ]
    assert_line "<6>INFO: <3>forged by the OS update"
    assert_line "<6>INFO: <3>forged by update-core"
    assert_no_line_starting "<3>forged"
}
