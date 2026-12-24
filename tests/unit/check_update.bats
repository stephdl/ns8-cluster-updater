load helpers

setup() {
    setup_fakes
}

teardown() {
    check_refused
}

CHECK="curl -fs --max-time 10 -o /dev/null -w %{redirect_url} https://github.com/stephdl/ns8-cluster-updater/releases/latest"

# The tests run as root in a container: another user must reach the fakes and write their log.
open_fake_dir() {
    local dir=$BATS_TEST_TMPDIR
    while [ "$dir" != /tmp ]; do
        chmod a+rx "$dir"
        dir=$(dirname "$dir")
    done
    chmod -R a+rwX "$FAKE_DIR"
}

# check_version SCRIPT_VERSION LATEST_TAG
check_version() {
    stamp_script "$1"
    answer_out curl "$RELEASE_URL/$2"
    run bash "$SCRIPT_RUN" --check-update
}

@test "the same release exits 0" {
    check_version 1.1.0 1.1.0
    [ "$status" -eq 0 ]
    assert_output_has "INFO: script is up to date (1.1.0)"
    assert_calls "$CHECK"
}

@test "an older release exits 2 and names both versions" {
    check_version 1.0.10 1.1.0
    [ "$status" -eq 2 ]
    assert_output_has "WARN: newer ns8-cluster-updater release available: 1.0.10 -> 1.1.0, see https://github.com/stephdl/ns8-cluster-updater#install"
}

@test "1.9.0 is older than 1.10.0" {
    check_version 1.9.0 1.10.0
    [ "$status" -eq 2 ]
    assert_output_has "1.9.0 -> 1.10.0"
}

@test "1.10.0 is newer than 1.9.0" {
    check_version 1.10.0 1.9.0
    [ "$status" -eq 0 ]
    assert_output_has "script is up to date (1.10.0)"
}

@test "a development build exits 0 and names the latest release" {
    answer_out curl "$RELEASE_URL/1.1.0"
    run bash "$SCRIPT" --check-update
    [ "$status" -eq 0 ]
    assert_output_has "INFO: development build, latest release is 1.1.0"
}

@test "GitHub that does not answer exits 1" {
    stamp_script 1.1.0
    answer_rc curl 6
    run bash "$SCRIPT_RUN" --check-update
    [ "$status" -eq 1 ]
    assert_output_has "INFO: cannot reach GitHub, script update check skipped"
    assert_calls "$CHECK"
}

@test "GitHub that answers with an error exits 1" {
    stamp_script 1.1.0
    answer_rc curl 22
    run bash "$SCRIPT_RUN" --check-update
    [ "$status" -eq 1 ]
}

@test "no redirect exits 1" {
    stamp_script 1.0.10
    : > "$FAKE_DIR/answers/curl"
    run bash "$SCRIPT_RUN" --check-update
    [ "$status" -eq 1 ]
    assert_output_has "cannot reach GitHub"
}

@test "a redirect that is not a release exits 1" {
    local url
    stamp_script 1.0.10
    for url in \
        "https://github.com/stephdl/ns8-cluster-updater/releases" \
        "https://github.com/stephdl/ns8-cluster-updater/releases/tag/" \
        "https://github.com/stephdl/ns8-cluster-updater/issues/1" \
        "https://example.com/stephdl/ns8-cluster-updater/releases/tag/1.1.0" \
        "https://github.com/other/ns8-cluster-updater/releases/tag/1.1.0"; do
        answer_out curl "$url"
        run bash "$SCRIPT_RUN" --check-update
        [ "$status" -eq 1 ]
    done
}

# check_update must not stop the run, an old script still updates the cluster.
@test "a run goes on when a newer release exists" {
    stamp_script 1.0.10
    answer_out curl "$RELEASE_URL/1.1.0"
    answer_out leader False
    run bash "$SCRIPT_RUN" --all
    [ "$status" -eq 0 ]
    assert_output_has "WARN: newer ns8-cluster-updater release available: 1.0.10 -> 1.1.0"
    assert_calls "$CHECK" "runagent leader"
}

@test "a run goes on when GitHub does not answer" {
    answer_rc curl 6
    answer_out leader False
    run bash "$SCRIPT" --all
    [ "$status" -eq 0 ]
    assert_output_has "cannot reach GitHub, script update check skipped"
    assert_calls "$CHECK" "runagent leader"
}

@test "--check-update works without root and takes no lock" {
    answer_out curl "$RELEASE_URL/1.1.0"
    open_fake_dir
    run setpriv --reuid=65534 --regid=65534 --clear-groups bash "$SCRIPT" --check-update
    [ "$status" -eq 0 ]
    assert_output_has "INFO: development build, latest release is 1.1.0"
    assert_calls "$CHECK"
    [ ! -e "$LOCK" ]
}

@test "--check-update works while another run holds the lock" {
    answer_out curl "$RELEASE_URL/1.1.0"
    exec 8> "$LOCK"
    flock -n 8
    run bash "$SCRIPT" --check-update
    exec 8>&-
    [ "$status" -eq 0 ]
    assert_output_has "INFO: development build, latest release is 1.1.0"
    assert_calls "$CHECK"
}
