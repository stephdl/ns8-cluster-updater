load helpers

setup() {
    setup_fakes
    answer_out curl "$RELEASE_URL/1.1.0"
}

teardown() {
    check_refused
}

CHECK="curl -fs --max-time 10 -o /dev/null -w %{redirect_url} https://github.com/stephdl/ns8-cluster-updater/releases/latest"

# The node is the leader without a subscription: the checks are passed.
leader_ready() {
    answer_out leader True
    answer_out task_cluster_get-cluster-status '{"nodes": [{"id": 1, "local": true}]}'
    answer_out task_cluster_get-subscription '{"subscription": null}'
}

@test "not root exits 1 and calls nothing" {
    run setpriv --reuid=65534 --regid=65534 --clear-groups bash "$SCRIPT" --all
    [ "$status" -eq 1 ]
    assert_output_has "FATAL: must run as root"
    assert_untouched
}

@test "no runagent exits 1 and calls nothing" {
    unlink "$FAKE_DIR/bin/runagent"
    run bash "$SCRIPT" --all
    [ "$status" -eq 1 ]
    assert_output_has "FATAL: runagent not found, not an NS8 node"
    assert_untouched
}

@test "a run already in progress exits 1 and calls nothing" {
    exec 8> "$LOCK"
    flock -n 8
    run bash "$SCRIPT" --all
    exec 8>&-
    [ "$status" -eq 1 ]
    assert_output_has "FATAL: another ns8-cluster-updater run is in progress"
    assert_calls
}

@test "the lock is free after a run" {
    answer_out leader False
    run bash "$SCRIPT" --all
    [ "$status" -eq 0 ]
    exec 8> "$LOCK"
    flock -n 8
    exec 8>&-
}

# Each step alone: a guard that applies to one step only would pass --all.
@test "a worker node exits 0 and sends no update" {
    local flag
    answer_out leader False
    for flag in --all --core --modules --os; do
        : > "$FAKE_DIR/calls.log"
        run bash "$SCRIPT" "$flag"
        echo "option: $flag" >&2
        [ "$status" -eq 0 ]
        assert_output_has "this node is not the cluster leader"
        assert_calls "$CHECK" "runagent leader"
    done
}

@test "a leader that cannot be read exits 1 and sends no update" {
    answer_rc leader 1
    run bash "$SCRIPT" --all
    [ "$status" -eq 1 ]
    assert_output_has "FATAL: cannot read the cluster leader from Redis"
    assert_calls "$CHECK" "runagent leader"
}

@test "a cluster status that fails exits 1 and sends no update" {
    answer_out leader True
    answer_rc task_cluster_get-cluster-status 1
    run bash "$SCRIPT" --all
    [ "$status" -eq 1 ]
    assert_output_has "FATAL: get-cluster-status failed"
    assert_calls "$CHECK" "runagent leader" "runagent task cluster get-cluster-status null"
}

@test "a subscription that cannot be read exits 1 and sends no update" {
    leader_ready
    answer_rc task_cluster_get-subscription 1
    run bash "$SCRIPT" --all
    [ "$status" -eq 1 ]
    assert_output_has "FATAL: get-subscription failed"
    assert_calls "$CHECK" "runagent leader" "runagent task cluster get-cluster-status null" \
        "runagent task cluster get-subscription null"
}

@test "a cluster with a subscription exits 0 and sends no update" {
    leader_ready
    local flag
    answer_out task_cluster_get-subscription '{"subscription": {"provider": "nsent", "system_id": "abc"}}'
    for flag in --all --core --modules --os; do
        : > "$FAKE_DIR/calls.log"
        run bash "$SCRIPT" "$flag"
        echo "option: $flag" >&2
        [ "$status" -eq 0 ]
        assert_output_has "subscription found, updates are handled by NS8 automatic updates, nothing to do"
        assert_calls "$CHECK" "runagent leader" "runagent task cluster get-cluster-status null" \
            "runagent task cluster get-subscription null"
    done
}

# Control for the test above: without a subscription the run goes on.
@test "a cluster without a subscription goes on to the update steps" {
    leader_ready
    answer_out view_updates '[]'
    run bash "$SCRIPT" --modules
    [ "$status" -eq 0 ]
    assert_output_has "no app update available, skipping update-modules"
    assert_calls "$CHECK" "runagent leader" "runagent task cluster get-cluster-status null" \
        "runagent task cluster get-subscription null" "runagent view updates"
}
