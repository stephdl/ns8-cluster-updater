load helpers

setup() {
    setup_fakes
}

teardown() {
    check_refused
}

# Each fake writes to its own folder: the real teardown check must stay clean.
@test "a call with no prepared answer is refused with exit 99" {
    local name inner="$BATS_TEST_TMPDIR/inner"
    for name in dnf rpm sleep curl; do
        mkdir -p "$inner/$name/answers"
        run env FAKE_DIR="$inner/$name" "$FAKES/$name" some args
        [ "$status" -eq 99 ]
        [ "$(cat "$inner/$name/refused")" = "$name some args" ]
    done
}

@test "a runagent call that is not recognised is refused with exit 99" {
    local inner="$BATS_TEST_TMPDIR/inner"
    mkdir -p "$inner/answers"
    run env FAKE_DIR="$inner" "$FAKES/runagent" python3 -c 'print(1)'
    [ "$status" -eq 99 ]
    [ -s "$inner/refused" ]
}

@test "teardown fails when a call was refused" {
    mkdir -p "$BATS_TEST_TMPDIR/inner/answers"
    run env FAKE_DIR="$BATS_TEST_TMPDIR/inner" "$FAKES/dnf" makecache
    local outer=$FAKE_DIR
    FAKE_DIR=$BATS_TEST_TMPDIR/inner
    run check_refused
    FAKE_DIR=$outer
    [ "$status" -eq 1 ]
}

@test "a prepared answer is returned with its exit code" {
    answer_out dnf "some output"
    answer_rc dnf 3
    run dnf makecache
    [ "$status" -eq 3 ]
    [ "$output" = "some output" ]
    assert_calls "dnf makecache"
}

@test "a repository view other than managed is refused with exit 99" {
    local inner="$BATS_TEST_TMPDIR/inner"
    mkdir -p "$inner/answers"
    echo '[]' > "$inner/answers/view_updates"
    run env FAKE_DIR="$inner" "$FAKES/runagent" python3 -c 'cluster.modules.select_repo_view("latest")' updates
    [ "$status" -eq 99 ]
    [ -s "$inner/refused" ]
}

@test "the managed repository view is answered" {
    local inner="$BATS_TEST_TMPDIR/inner"
    mkdir -p "$inner/answers"
    echo '[]' > "$inner/answers/view_updates"
    run env FAKE_DIR="$inner" "$FAKES/runagent" python3 -c 'cluster.modules.select_repo_view("managed")' updates
    [ "$status" -eq 0 ]
    [ "$output" = "[]" ]
}

@test "a numbered answer is for that call only" {
    answer_out sleep "default"
    answer_out_n sleep 2 "second"
    answer_rc_n sleep 2 4
    run sleep 1
    [ "$status" -eq 0 ]
    [ "$output" = "default" ]
    run sleep 1
    [ "$status" -eq 4 ]
    [ "$output" = "second" ]
    run sleep 1
    [ "$status" -eq 0 ]
    [ "$output" = "default" ]
}

@test "an error answer goes to stderr only" {
    answer_err dnf "on stderr"
    run --separate-stderr dnf makecache
    [ "$status" -eq 0 ]
    [ -z "$output" ]
    [ "$stderr" = "on stderr" ]
}

@test "dnf answers by what it is asked" {
    answer_out dnf_repoquery "packages"
    answer_rc dnf_needs-restarting-help 1
    answer_rc dnf_needs-restarting 2
    run dnf repoquery --latest-limit=1
    [ "$output" = "packages" ]
    run dnf needs-restarting --help
    [ "$status" -eq 1 ]
    run dnf -q needs-restarting -r
    [ "$status" -eq 2 ]
}
