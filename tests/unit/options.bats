load helpers

setup() {
    setup_fakes
    SCRIPT_RUN=$SCRIPT
}

teardown() {
    check_refused
}

@test "no option prints the help on stdout and does nothing" {
    run --separate-stderr bash "$SCRIPT_RUN"
    [ "$status" -eq 0 ]
    [[ "$output" == "Usage: ns8-cluster-updater.sh"* ]]
    [ -z "$stderr" ]
    assert_untouched
}

@test "-h prints the help and does nothing" {
    run bash "$SCRIPT_RUN" -h
    [ "$status" -eq 0 ]
    assert_output_has "No flag given: print this help, do nothing."
    assert_untouched
}

@test "--help prints the help and does nothing" {
    run bash "$SCRIPT_RUN" --help
    [ "$status" -eq 0 ]
    assert_output_has "No flag given: print this help, do nothing."
    assert_untouched
}

@test "unknown option exits 1" {
    run bash "$SCRIPT_RUN" --bogus
    [ "$status" -eq 1 ]
    assert_output_has "unknown option: --bogus"
    assert_output_has "Usage: ns8-cluster-updater.sh"
    assert_untouched
}

@test "unknown option after a valid one exits 1 and does nothing" {
    run bash "$SCRIPT_RUN" --core --bogus
    [ "$status" -eq 1 ]
    assert_output_has "unknown option: --bogus"
    assert_untouched
}

@test "--check-update with --core exits 1" {
    run bash "$SCRIPT_RUN" --check-update --core
    [ "$status" -eq 1 ]
    assert_output_has "--check-update can't be combined with other options"
    assert_untouched
}

@test "--check-update with --modules exits 1" {
    run bash "$SCRIPT_RUN" --modules --check-update
    [ "$status" -eq 1 ]
    assert_output_has "--check-update can't be combined with other options"
    assert_untouched
}

@test "--check-update with --os exits 1" {
    run bash "$SCRIPT_RUN" --check-update --os
    [ "$status" -eq 1 ]
    assert_output_has "--check-update can't be combined with other options"
    assert_untouched
}

@test "--check-update with --all exits 1" {
    run bash "$SCRIPT_RUN" --check-update --all
    [ "$status" -eq 1 ]
    assert_output_has "--check-update can't be combined with other options"
    assert_untouched
}

@test "--check-update with --os-allow-minor exits 1" {
    run bash "$SCRIPT_RUN" --check-update --os-allow-minor
    [ "$status" -eq 1 ]
    assert_output_has "--check-update can't be combined with other options"
    assert_untouched
}

@test "--os-allow-minor alone exits 1" {
    run bash "$SCRIPT_RUN" --os-allow-minor
    [ "$status" -eq 1 ]
    assert_output_has "--os-allow-minor needs --os or --all"
    assert_untouched
}

@test "--os-allow-minor with --core only exits 1" {
    run bash "$SCRIPT_RUN" --core --modules --os-allow-minor
    [ "$status" -eq 1 ]
    assert_output_has "--os-allow-minor needs --os or --all"
    assert_untouched
}

# As another user the run stops at the root check: the options passed.
@test "--os-allow-minor with --os is accepted" {
    run setpriv --reuid=65534 --regid=65534 --clear-groups bash "$SCRIPT_RUN" --os-allow-minor --os
    [ "$status" -eq 1 ]
    assert_output_has "FATAL: must run as root"
    assert_untouched
}

@test "--os-allow-minor with --all is accepted" {
    run setpriv --reuid=65534 --regid=65534 --clear-groups bash "$SCRIPT_RUN" --all --os-allow-minor
    [ "$status" -eq 1 ]
    assert_output_has "FATAL: must run as root"
    assert_untouched
}
