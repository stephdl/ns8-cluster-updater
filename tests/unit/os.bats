load helpers

setup() {
    setup_fakes
}

teardown() {
    check_refused
}

U1='runagent task node/1 update-os null'
U2='runagent task node/2 update-os null'
U3='runagent task node/3 update-os null'

@test "no new release updates the three nodes, one after the other" {
    rocky3
    run bash "$SCRIPT" --os
    [ "$status" -eq 0 ]
    assert_output_has "INFO: Rocky Linux release 9.7, no minor release change"
    assert_output_has "OK: OS update node 3"
    assert_calls "${HEAD_CALLS[@]}" "$C_NODES" "$C_REPO" \
        "$C_REPO" "$U1" "$C_REBOOT_PROBE" "$C_REBOOT" \
        "$C_REPO" "$U2" \
        "$C_REPO" "$U3"
}

@test "a new minor release skips the OS step on every node, before any update" {
    rocky3
    answer_out dnf_repoquery $'rocky-release 9.8 1.el9\nbash 5.1 3.el9_8'
    run bash "$SCRIPT" --os
    [ "$status" -eq 0 ]
    assert_output_has "WARN: OS update skipped on all nodes: Rocky Linux release change pending (9.7 -> 9.8), rerun with --os-allow-minor to accept it"
    assert_calls "${HEAD_CALLS[@]}" "$C_NODES" "$C_REPO"
}

@test "a new minor release does not stop core and apps, exit 0" {
    rocky3
    nothing_pending
    answer_out dnf_repoquery $'rocky-release 9.8 1.el9'
    run bash "$SCRIPT" --all
    [ "$status" -eq 0 ]
    assert_calls "${HEAD_CALLS[@]}" "$C_NODES" "$C_REPO" "$C_VIEW_CORE" "$C_VIEW_UPDATES"
}

@test "Rocky nodes on two releases skip the OS step" {
    rocky3
    nodes_answer "$(node_json 1 'Rocky Linux' 9.6)" "$(node_json 2 'Rocky Linux' 9.7)" "$(node_json 3 'Rocky Linux' 9.7)"
    run bash "$SCRIPT" --os
    [ "$status" -eq 0 ]
    assert_output_has "Rocky Linux release change pending (9.6 9.7 -> 9.7)"
    assert_calls "${HEAD_CALLS[@]}" "$C_NODES" "$C_REPO"
}

@test "an elX_Y tag newer than rocky-release counts as a new minor release" {
    rocky3
    answer_out dnf_repoquery $'rocky-release 9.7 1.el9\nkernel-core 5.14.0 611.el9_8'
    run bash "$SCRIPT" --os
    [ "$status" -eq 0 ]
    assert_output_has "Rocky Linux release change pending (9.7 -> 9.8)"
    assert_calls "${HEAD_CALLS[@]}" "$C_NODES" "$C_REPO"
}

@test "9.10 is newer than 9.9" {
    rocky3
    nodes_answer "$(node_json 1 'Rocky Linux' 9.9)" "$(node_json 2 'Rocky Linux' 9.9)" "$(node_json 3 'Rocky Linux' 9.9)"
    answer_out dnf_repoquery $'rocky-release 9.9 1.el9\nbash 5.1 3.el9_10'
    run bash "$SCRIPT" --os
    [ "$status" -eq 0 ]
    assert_output_has "Rocky Linux release change pending (9.9 -> 9.10)"
    assert_calls "${HEAD_CALLS[@]}" "$C_NODES" "$C_REPO"
}

@test "--os-allow-minor updates every node without looking at the repositories" {
    rocky3
    answer_out dnf_repoquery $'rocky-release 9.8 1.el9'
    run bash "$SCRIPT" --os --os-allow-minor
    [ "$status" -eq 0 ]
    assert_output_has "INFO: minor release check skipped (--os-allow-minor)"
    assert_calls "${HEAD_CALLS[@]}" "$C_NODES" "$U1" "$C_REBOOT_PROBE" "$C_REBOOT" "$U2" "$U3"
}

@test "a release that appears before the second node stops there" {
    rocky3
    answer_out_n dnf_repoquery 3 $'rocky-release 9.8 1.el9'
    run bash "$SCRIPT" --os
    [ "$status" -eq 0 ]
    assert_output_has "WARN: OS update stopped before node 2: Rocky Linux 9.8 appeared during the run, nodes left are still on 9.7, rerun with --os-allow-minor to accept it"
    assert_calls "${HEAD_CALLS[@]}" "$C_NODES" "$C_REPO" \
        "$C_REPO" "$U1" "$C_REBOOT_PROBE" "$C_REBOOT" \
        "$C_REPO"
}

@test "a release that appears between two nodes does not stop core and apps, exit 0" {
    rocky3
    nothing_pending
    answer_out_n dnf_repoquery 3 $'rocky-release 9.8 1.el9'
    run bash "$SCRIPT" --all
    [ "$status" -eq 0 ]
    assert_calls "${HEAD_CALLS[@]}" "$C_NODES" "$C_REPO" \
        "$C_REPO" "$U1" "$C_REBOOT_PROBE" "$C_REBOOT" \
        "$C_REPO" \
        "$C_VIEW_CORE" "$C_VIEW_UPDATES"
}

@test "a lookup that fails between two nodes stops there, core and apps run, exit 1" {
    rocky3
    nothing_pending
    answer_rc_n dnf_repoquery 3 1
    run bash "$SCRIPT" --all
    [ "$status" -eq 1 ]
    assert_output_has "FAIL: cannot read the newest Rocky Linux release from ns-baseos, OS update stopped before node 2"
    assert_output_has "FAIL: requested steps done, OS update not run on all nodes: minor release check failed"
    assert_calls "${HEAD_CALLS[@]}" "$C_NODES" "$C_REPO" \
        "$C_REPO" "$U1" "$C_REBOOT_PROBE" "$C_REBOOT" \
        "$C_REPO" \
        "$C_VIEW_CORE" "$C_VIEW_UPDATES"
}

@test "a lookup that prints nothing between two nodes stops there, exit 1" {
    rocky3
    answer_out_n dnf_repoquery 3 ""
    run bash "$SCRIPT" --os
    [ "$status" -eq 1 ]
    assert_output_has "OS update stopped before node 2"
    assert_calls "${HEAD_CALLS[@]}" "$C_NODES" "$C_REPO" \
        "$C_REPO" "$U1" "$C_REBOOT_PROBE" "$C_REBOOT" \
        "$C_REPO"
}

@test "a Debian node is skipped and the Rocky nodes are updated" {
    rocky3
    nodes_answer "$(node_json 1 'Rocky Linux' 9.7)" "$(node_json 2 'Debian GNU/Linux' 13)" "$(node_json 3 'Rocky Linux' 9.7)"
    run bash "$SCRIPT" --os
    [ "$status" -eq 0 ]
    assert_output_has "WARN: OS update node 2 (node2.example.org, Debian GNU/Linux): no NS8 repositories on this OS, update it locally, skipped"
    assert_calls "${HEAD_CALLS[@]}" "$C_NODES" "$C_REPO" \
        "$C_REPO" "$U1" "$C_REBOOT_PROBE" "$C_REBOOT" \
        "$C_REPO" "$U3"
}

@test "a node with no OS in the metrics stops the run before any update" {
    rocky3
    nodes_answer "$(node_json 1 'Rocky Linux' 9.7)" '{"node_id":2,"fqdn":"node2.example.org"}' "$(node_json 3 'Rocky Linux' 9.7)"
    run bash "$SCRIPT" --os
    [ "$status" -eq 1 ]
    assert_output_has "FATAL: OS unknown on node(s) 2, metrics unavailable, check the metrics module"
    assert_calls "${HEAD_CALLS[@]}" "$C_NODES"
}

@test "a node with an empty OS name stops the run, core and apps do not start" {
    rocky3
    nothing_pending
    nodes_answer "$(node_json 1 'Rocky Linux' 9.7)" "$(node_json 2 '' '')" "$(node_json 3 '' '')"
    run bash "$SCRIPT" --all
    [ "$status" -eq 1 ]
    assert_output_has "FATAL: OS unknown on node(s) 2,3"
    assert_calls "${HEAD_CALLS[@]}" "$C_NODES"
}

@test "a node missing from list-nodes stops the run" {
    rocky3
    nodes_answer "$(node_json 1 'Rocky Linux' 9.7)" "$(node_json 3 'Rocky Linux' 9.7)"
    run bash "$SCRIPT" --os
    [ "$status" -eq 1 ]
    assert_output_has "FATAL: OS unknown on node(s) 2"
    assert_calls "${HEAD_CALLS[@]}" "$C_NODES"
}

@test "an NS7 migration node is only logged" {
    rocky3
    nodes_answer "$(node_json 1 'Rocky Linux' 9.7)" "$(node_json 2 'Rocky Linux' 9.7)" "$(node_json 3 'Rocky Linux' 9.7)" \
        '{"node_id":4,"fqdn":"old.example.org","role":"ns7migration"}'
    run bash "$SCRIPT" --os
    [ "$status" -eq 0 ]
    assert_output_has "INFO: node 4: NS7 migration node, nothing to update from NS8"
    assert_calls "${HEAD_CALLS[@]}" "$C_NODES" "$C_REPO" \
        "$C_REPO" "$U1" "$C_REBOOT_PROBE" "$C_REBOOT" \
        "$C_REPO" "$U2" \
        "$C_REPO" "$U3"
}

@test "a dnf that prints nothing skips the OS step, then core and apps run, exit 1" {
    rocky3
    nothing_pending
    answer_empty dnf_repoquery
    run bash "$SCRIPT" --all
    [ "$status" -eq 1 ]
    assert_output_has "FAIL: cannot read the newest Rocky Linux release from ns-baseos, OS update skipped on all nodes"
    assert_output_has "FAIL: requested steps done, OS update not run on all nodes: minor release check failed"
    assert_calls "${HEAD_CALLS[@]}" "$C_NODES" "$C_REPO" "$C_VIEW_CORE" "$C_VIEW_UPDATES"
}

@test "a dnf that fails skips the OS step, then core and apps run, exit 1" {
    rocky3
    nothing_pending
    answer_rc dnf_repoquery 1
    run bash "$SCRIPT" --all
    [ "$status" -eq 1 ]
    assert_output_has "FAIL: cannot read the newest Rocky Linux release from ns-baseos"
    assert_calls "${HEAD_CALLS[@]}" "$C_NODES" "$C_REPO" "$C_VIEW_CORE" "$C_VIEW_UPDATES"
}

@test "a failed node does not stop the others, the run ends with exit 1" {
    rocky3
    answer_rc task_node_2_update-os 3
    answer_err task_node_2_update-os "dnf: no space left"
    run bash "$SCRIPT" --os
    [ "$status" -eq 1 ]
    assert_output_has "INFO: dnf: no space left"
    assert_output_has "FAIL: OS update node 2 (exit 3)"
    assert_output_has "OK: OS update node 3"
    assert_output_has "FAIL: requested steps done, OS update failed on at least one node"
    assert_calls "${HEAD_CALLS[@]}" "$C_NODES" "$C_REPO" \
        "$C_REPO" "$U1" "$C_REBOOT_PROBE" "$C_REBOOT" \
        "$C_REPO" "$U2" \
        "$C_REPO" "$U3"
}

@test "a failed node does not stop core and apps, the run ends with exit 1" {
    rocky3
    nothing_pending
    answer_rc task_node_3_update-os 1
    run bash "$SCRIPT" --all
    [ "$status" -eq 1 ]
    assert_output_has "INFO: no core update available, skipping update-core"
    assert_output_has "INFO: no app update available, skipping update-modules"
    assert_output_has "FAIL: requested steps done, OS update failed on at least one node"
    assert_calls "${HEAD_CALLS[@]}" "$C_NODES" "$C_REPO" \
        "$C_REPO" "$U1" "$C_REBOOT_PROBE" "$C_REBOOT" \
        "$C_REPO" "$U2" \
        "$C_REPO" "$U3" \
        "$C_VIEW_CORE" "$C_VIEW_UPDATES"
}

@test "a node updated with no error ends the run with exit 0" {
    rocky3
    run bash "$SCRIPT" --os
    [ "$status" -eq 0 ]
    assert_output_has "OK: requested steps done"
}

@test "a reboot needed on this node is reported" {
    rocky3
    answer_rc dnf_needs-restarting 1
    run bash "$SCRIPT" --os
    [ "$status" -eq 0 ]
    assert_output_has "INFO: reboot needed on this node: yes"
    assert_output_has "WARN: reboot this node manually, script does not reboot"
}

@test "no reboot needed on this node is reported" {
    rocky3
    run bash "$SCRIPT" --os
    assert_output_has "INFO: reboot needed on this node: no"
    assert_output_has "INFO: reboot state of other nodes is not reported"
}

@test "a node that fails is still checked for a reboot" {
    rocky3
    answer_rc task_node_1_update-os 1
    answer_rc dnf_needs-restarting 1
    run bash "$SCRIPT" --os
    [ "$status" -eq 1 ]
    assert_output_has "FAIL: OS update node 1 (exit 1)"
    assert_output_has "INFO: reboot needed on this node: yes"
}

@test "this node on another OS gets no update and no reboot check" {
    rocky3
    nodes_answer "$(node_json 1 'Debian GNU/Linux' 13)" "$(node_json 2 'Rocky Linux' 9.7)" "$(node_json 3 'Rocky Linux' 9.7)"
    run bash "$SCRIPT" --os
    [ "$status" -eq 0 ]
    assert_output_has "INFO: this node got no OS update, reboot state not checked"
    assert_calls "${HEAD_CALLS[@]}" "$C_NODES" "$C_REPO" \
        "$C_REPO" "$U2" \
        "$C_REPO" "$U3"
}

# Without the dnf plugin the script compares the newest kernel with the running one.
@test "without the needs-restarting plugin, an installed kernel that is not running needs a reboot" {
    rocky3
    answer_rc dnf_needs-restarting-help 1
    answer_out rpm 'kernel-core-0.0.0-0.el9.x86_64 Mon 01 Jan 2024 10:00:00 AM UTC'
    run bash "$SCRIPT" --os
    [ "$status" -eq 0 ]
    assert_output_has "INFO: reboot needed on this node: yes"
}

@test "without the needs-restarting plugin, the running kernel needs no reboot" {
    rocky3
    answer_rc dnf_needs-restarting-help 1
    answer_out rpm "kernel-core-$(uname -r) Mon 01 Jan 2024 10:00:00 AM UTC"
    run bash "$SCRIPT" --os
    [ "$status" -eq 0 ]
    assert_output_has "INFO: reboot needed on this node: no"
}
