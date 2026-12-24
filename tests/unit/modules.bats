load helpers

setup() {
    setup_fakes
    cluster3
}

teardown() {
    check_refused
}

TWO_PENDING='[{"id":"mail1","version":"1.0.0","update":"1.1.0","node":1},{"id":"mail2","version":"1.0.0","update":"1.1.0","node":2}]'
ONE_PENDING='[{"id":"mail2","version":"1.0.0","update":"1.1.0","node":2}]'
BEFORE='{"mail":[{"id":"mail1","version":"1.0.0","node":1},{"id":"mail2","version":"1.0.0","node":2}]}'
AFTER='{"mail":[{"id":"mail1","version":"1.1.0","node":1},{"id":"mail2","version":"1.0.0","node":2}]}'

# Apps to update: the installed versions are read before and after update-modules.
modules_pending() {
    answer_out_n view_updates 1 "$TWO_PENDING"
    answer_out_n task_cluster_list-installed-modules 1 "$BEFORE"
    answer_out_n task_cluster_list-installed-modules 2 "$AFTER"
    answer_empty task_cluster_update-modules
}

@test "nothing pending sends no update-modules" {
    answer_out view_updates '[]'
    run bash "$SCRIPT" --modules
    [ "$status" -eq 0 ]
    assert_output_has "INFO: no app update available, skipping update-modules"
    assert_calls "${HEAD_CALLS[@]}" "$C_VIEW_UPDATES"
}

@test "pending updates send update-modules once" {
    modules_pending
    answer_out_n view_updates 2 '[]'
    run bash "$SCRIPT" --modules
    [ "$status" -eq 0 ]
    assert_output_has "OK: update-modules"
    assert_output_has "OK: no pending app updates left"
    assert_calls "${HEAD_CALLS[@]}" "$C_VIEW_UPDATES" "$C_INSTALLED" "$C_UPDATE_MODULES" "$C_INSTALLED" "$C_VIEW_UPDATES"
}

@test "only the instances that changed are in the log" {
    modules_pending
    answer_out_n view_updates 2 '[]'
    run bash "$SCRIPT" --modules
    [ "$status" -eq 0 ]
    assert_line "<6>INFO: app instances: version changes:"
    assert_line "<6>INFO: mail1 (node 1): 1.0.0 -> 1.1.0"
    assert_no_line_starting "<6>INFO: mail2 "
}

@test "updates left give a warning and exit 0" {
    modules_pending
    answer_out_n view_updates 2 "$ONE_PENDING"
    run bash "$SCRIPT" --modules
    [ "$status" -eq 0 ]
    assert_output_has "WARN: still 1 app update(s) pending after update-modules"
    assert_calls "${HEAD_CALLS[@]}" "$C_VIEW_UPDATES" "$C_INSTALLED" "$C_UPDATE_MODULES" "$C_INSTALLED" "$C_VIEW_UPDATES"
}

@test "a failed update-modules exits 1" {
    modules_pending
    answer_out task_cluster_update-modules "module update error"
    answer_rc task_cluster_update-modules 1
    run bash "$SCRIPT" --modules
    [ "$status" -eq 1 ]
    assert_output_has "FAIL: update-modules (exit 1)"
    assert_output_has "FATAL: modules update failed"
    assert_calls "${HEAD_CALLS[@]}" "$C_VIEW_UPDATES" "$C_INSTALLED" "$C_UPDATE_MODULES"
}

@test "an updates view that cannot be read exits 1 and sends no update-modules" {
    answer_rc view_updates 1
    run bash "$SCRIPT" --modules
    [ "$status" -eq 1 ]
    assert_output_has "FATAL: list-updates failed"
    assert_calls "${HEAD_CALLS[@]}" "$C_VIEW_UPDATES"
}
