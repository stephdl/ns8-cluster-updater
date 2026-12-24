# Loaded by every .bats file. The script takes a root lock in /run: only run.sh is safe.
if [ "${NS8_UNIT_CONTAINER:-}" != 1 ]; then
    echo "run tests/unit/run.sh, the tests need a container" >&2
    exit 1
fi

bats_require_minimum_version 1.5.0

SCRIPT=${SCRIPT:-$BATS_TEST_DIRNAME/../../ns8-cluster-updater.sh}
FAKES=${FAKES:-$BATS_TEST_DIRNAME/fakes}
LOCK=/run/ns8-cluster-updater.lock
RELEASE_URL=https://github.com/stephdl/ns8-cluster-updater/releases/tag

# Fresh fakes in front of the PATH, and no lock left by an earlier test.
setup_fakes() {
    FAKE_DIR=$BATS_TEST_TMPDIR/fake
    export FAKE_DIR
    mkdir -p "$FAKE_DIR/answers" "$FAKE_DIR/bin"
    : > "$FAKE_DIR/calls.log"
    local name
    for name in runagent dnf curl rpm sleep; do
        ln -s "$FAKES/$name" "$FAKE_DIR/bin/$name"
    done
    PATH=$FAKE_DIR/bin:$PATH
    rm -f "$LOCK"
}

# A call that no test prepared fails the test, even if the script swallowed its exit code.
check_refused() {
    if [ -e "$FAKE_DIR/refused" ]; then
        echo "call with no prepared answer:" >&2
        cat "$FAKE_DIR/refused" >&2
        return 1
    fi
}

# answer_out KEY TEXT: the fake prints TEXT and exits 0.
answer_out() {
    printf '%s\n' "$2" > "$FAKE_DIR/answers/$1"
}

# answer_rc KEY CODE: the fake exits with CODE (add answer_out for its output).
answer_rc() {
    printf '%s\n' "$2" > "$FAKE_DIR/answers/$1.rc"
}

# The script with VERSION stamped like the release workflow does.
stamp_script() {
    sed "s/^VERSION=dev\$/VERSION=$1/" "$SCRIPT" > "$BATS_TEST_TMPDIR/script.sh"
    grep -qx "VERSION=$1" "$BATS_TEST_TMPDIR/script.sh"
    SCRIPT_RUN=$BATS_TEST_TMPDIR/script.sh
}

# assert_calls LINE...: the fakes got exactly these calls, in this order. No line: no call.
assert_calls() {
    local want got
    want=$(printf '%s\n' "$@")
    got=$(cat "$FAKE_DIR/calls.log")
    if [ "$got" != "$want" ]; then
        printf 'calls differ\n--- want\n%s\n--- got\n%s\n' "$want" "$got" >&2
        return 1
    fi
}

# The script ran nothing and took no lock.
assert_untouched() {
    assert_calls
    [ ! -e "$LOCK" ]
}

assert_output_has() {
    [[ "$output" == *"$1"* ]] || { printf 'missing in output: %s\n--- output\n%s\n' "$1" "$output" >&2; return 1; }
}
