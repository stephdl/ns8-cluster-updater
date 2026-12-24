load helpers

setup() {
    setup_fakes
    cluster3
    answer_empty sleep
}

teardown() {
    check_refused
}

UPDATE_CORE='runagent task cluster update-core {"nodes":[1,2,3]}'
SLEEP='sleep 10'
CORE_PENDING='[{"instances":[{"id":"loki1","version":"1.0.0","update":"1.1.0","node_id":1},{"id":"loki2","version":"1.0.0","update":"1.1.0","node_id":2}]}]'
CORE_DONE='[{"instances":[{"id":"loki1","version":"1.1.0","update":"","node_id":1},{"id":"loki2","version":"1.1.0","update":"","node_id":2}]}]'
NOT_READY='TaskSubmissionCheckFailed: the agent is not registered'

# A core update that works, the cluster agent answers after the update-core.
core_pending() {
    answer_out_n view_core 1 "$CORE_PENDING"
    answer_out_n view_core 2 "$CORE_DONE"
    answer_empty task_cluster_update-core
}

# The cluster agent answers the first call, then fails every call. The real core prints the error on stderr only.
agent_never_ready() {
    answer_out_n task_cluster_get-cluster-status 1 '{"nodes":[{"id":1,"local":true},{"id":2,"local":false},{"id":3,"local":false}]}'
    answer_err task_cluster_get-cluster-status "$NOT_READY"
    answer_rc task_cluster_get-cluster-status 1
}

@test "nothing pending sends no update-core" {
    answer_out view_core '[{"instances":[{"id":"loki1","version":"1.0.0","update":"","node_id":1}]}]'
    run bash "$SCRIPT" --core
    [ "$status" -eq 0 ]
    assert_output_has "INFO: no core update available, skipping update-core"
    assert_calls "${HEAD_CALLS[@]}" "$C_VIEW_CORE"
}

@test "no core module at all sends no update-core" {
    answer_out view_core '[]'
    run bash "$SCRIPT" --core
    [ "$status" -eq 0 ]
    assert_calls "${HEAD_CALLS[@]}" "$C_VIEW_CORE"
}

@test "an update pending on one instance of two sends update-core" {
    answer_out_n view_core 1 '[{"instances":[{"id":"loki1","version":"1.0.0","update":"","node_id":1},{"id":"loki2","version":"1.0.0","update":"1.1.0","node_id":2}]}]'
    answer_out_n view_core 2 "$CORE_DONE"
    answer_empty task_cluster_update-core
    run bash "$SCRIPT" --core
    [ "$status" -eq 0 ]
    [ "$(count_calls "$UPDATE_CORE")" -eq 1 ]
}

@test "a pending update sends update-core once, with every node id" {
    core_pending
    run bash "$SCRIPT" --core
    [ "$status" -eq 0 ]
    assert_output_has "INFO: updating core on nodes: [1,2,3]"
    assert_output_has "OK: update-core"
    assert_output_has "OK: verify cluster status after core update"
    assert_calls "${HEAD_CALLS[@]}" "$C_VIEW_CORE" "$UPDATE_CORE" "$C_STATUS" "$C_VIEW_CORE"
}

@test "the version changes of the core are in the log" {
    core_pending
    run bash "$SCRIPT" --core
    [ "$status" -eq 0 ]
    assert_line "<6>INFO: core components: version changes:"
    assert_line "<6>INFO: loki1 (node 1): 1.0.0 -> 1.1.0"
    assert_line "<6>INFO: loki2 (node 2): 1.0.0 -> 1.1.0"
}

@test "a core that does not change is logged as no version change" {
    answer_out_n view_core 1 "$CORE_PENDING"
    answer_out_n view_core 2 "$CORE_PENDING"
    answer_empty task_cluster_update-core
    run bash "$SCRIPT" --core
    [ "$status" -eq 0 ]
    assert_output_has "INFO: core components: no version change"
}

@test "a failed update-core exits 1 and sends no update-modules" {
    answer_out view_core "$CORE_PENDING"
    answer_out task_cluster_update-core "core update error"
    answer_rc task_cluster_update-core 1
    run bash "$SCRIPT" --core --modules
    [ "$status" -eq 1 ]
    assert_output_has "FAIL: update-core (exit 1)"
    assert_output_has "FATAL: core update failed"
    assert_calls "${HEAD_CALLS[@]}" "$C_VIEW_CORE" "$UPDATE_CORE"
}

@test "a cluster agent not ready for two tries is waited for" {
    core_pending
    answer_err_n task_cluster_get-cluster-status 2 "$NOT_READY"
    answer_rc_n task_cluster_get-cluster-status 2 1
    answer_err_n task_cluster_get-cluster-status 3 "$NOT_READY"
    answer_rc_n task_cluster_get-cluster-status 3 1
    answer_out task_cluster_get-cluster-status '{"nodes":[{"id":1,"local":true}]}'
    answer_out_n task_cluster_get-cluster-status 1 '{"nodes":[{"id":1,"local":true},{"id":2,"local":false},{"id":3,"local":false}]}'
    run bash "$SCRIPT" --core
    [ "$status" -eq 0 ]
    assert_output_has "INFO: cluster agent ready after 3 attempts"
    assert_calls "${HEAD_CALLS[@]}" "$C_VIEW_CORE" "$UPDATE_CORE" \
        "$C_STATUS" "$SLEEP" "$C_STATUS" "$SLEEP" "$C_STATUS" \
        "$C_VIEW_CORE"
}

@test "a cluster agent that is never ready stops after 12 tries, exit 1" {
    core_pending
    agent_never_ready
    run bash "$SCRIPT" --core --modules
    [ "$status" -eq 1 ]
    assert_output_has "FAIL: verify cluster status after core update (exit 1)"
    assert_output_has "FATAL: cluster not responsive after core update"
    # One call of the leader check, then 12 tries and a sleep after each but the last.
    [ "$(count_calls "$C_STATUS")" -eq 13 ]
    [ "$(count_calls "$SLEEP")" -eq 11 ]
    [ "$(tail -1 "$FAKE_DIR/calls.log")" = "$C_STATUS" ]
}

@test "the last try of the wait can still succeed" {
    core_pending
    agent_never_ready
    answer_out_n task_cluster_get-cluster-status 13 '{"nodes":[{"id":1,"local":true}]}'
    answer_rc_n task_cluster_get-cluster-status 13 0
    run bash "$SCRIPT" --core
    [ "$status" -eq 0 ]
    assert_output_has "INFO: cluster agent ready after 12 attempts"
    [ "$(count_calls "$SLEEP")" -eq 11 ]
}

@test "another error than the missing agent stops at the first try" {
    core_pending
    answer_out_n task_cluster_get-cluster-status 1 '{"nodes":[{"id":1,"local":true},{"id":2,"local":false},{"id":3,"local":false}]}'
    answer_err task_cluster_get-cluster-status "boom: redis is down"
    answer_rc task_cluster_get-cluster-status 1
    run bash "$SCRIPT" --core --modules
    [ "$status" -eq 1 ]
    assert_output_has "INFO: boom: redis is down"
    assert_output_has "FATAL: cluster not responsive after core update"
    assert_calls "${HEAD_CALLS[@]}" "$C_VIEW_CORE" "$UPDATE_CORE" "$C_STATUS"
}

@test "a core view that cannot be read exits 1 and sends no update-core" {
    answer_rc view_core 1
    run bash "$SCRIPT" --core
    [ "$status" -eq 1 ]
    assert_output_has "FATAL: failed to fetch core modules status"
    assert_calls "${HEAD_CALLS[@]}" "$C_VIEW_CORE"
}
