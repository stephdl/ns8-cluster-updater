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

# answer_empty KEY: the fake prints nothing and exits 0.
answer_empty() {
    : > "$FAKE_DIR/answers/$1"
}

# answer_err KEY TEXT: the fake prints TEXT on stderr.
answer_err() {
    printf '%s\n' "$2" > "$FAKE_DIR/answers/$1.err"
}

# answer_out_n KEY N TEXT, answer_err_n KEY N TEXT and answer_rc_n KEY N CODE: the same, for the Nth call of KEY only.
answer_out_n() {
    printf '%s\n' "$3" > "$FAKE_DIR/answers/$1.$2"
}

answer_err_n() {
    printf '%s\n' "$3" > "$FAKE_DIR/answers/$1.$2.err"
}

answer_rc_n() {
    printf '%s\n' "$3" > "$FAKE_DIR/answers/$1.$2.rc"
}

# The calls of every run, written down by hand.
C_CHECK='curl -fs --max-time 10 -o /dev/null -w %{redirect_url} https://github.com/stephdl/ns8-cluster-updater/releases/latest'
C_LEADER='runagent leader'
C_STATUS='runagent task cluster get-cluster-status null'
C_SUBSCRIPTION='runagent task cluster get-subscription null'
C_NODES='runagent task cluster list-nodes null'
C_REPO='dnf -q --refresh --disablerepo=* --enablerepo=ns-baseos,ns-appstream repoquery --latest-limit=1 --qf %{name} %{version} %{release}\n'
C_REBOOT_PROBE='dnf needs-restarting --help'
C_REBOOT='dnf -q needs-restarting -r'
C_VIEW_CORE='runagent view core'
C_VIEW_UPDATES='runagent view updates'
C_INSTALLED='runagent task cluster list-installed-modules null'
C_UPDATE_MODULES='runagent task cluster update-modules {}'
HEAD_CALLS=("$C_CHECK" "$C_LEADER" "$C_STATUS" "$C_SUBSCRIPTION")

# The leader of three nodes, no subscription. Node 1 is this one.
cluster3() {
    answer_out curl "$RELEASE_URL/1.1.0"
    answer_out leader True
    answer_out task_cluster_get-cluster-status '{"nodes":[{"id":1,"local":true},{"id":2,"local":false},{"id":3,"local":false}]}'
    answer_out task_cluster_get-subscription '{"subscription":null}'
}

# node_json ID OS_NAME VERSION: a node of list-nodes, with the OS read by the metrics module.
node_json() {
    printf '{"node_id":%s,"fqdn":"node%s.example.org","os_release":{"name":"%s","version":"%s"}}' "$1" "$1" "$2" "$3"
}

# nodes_answer NODE_JSON...: the answer of list-nodes.
nodes_answer() {
    local IFS=,
    answer_out task_cluster_list-nodes "{\"nodes\":[$*]}"
}

# Three Rocky Linux 9.7 nodes with nothing new in the repositories, every update-os works.
# Node 1 needs no reboot.
rocky3() {
    local id
    cluster3
    nodes_answer "$(node_json 1 'Rocky Linux' 9.7)" "$(node_json 2 'Rocky Linux' 9.7)" "$(node_json 3 'Rocky Linux' 9.7)"
    answer_out dnf_repoquery 'rocky-release 9.7 1.el9'
    for id in 1 2 3; do
        answer_empty "task_node_${id}_update-os"
    done
    answer_empty dnf_needs-restarting-help
    answer_rc dnf_needs-restarting 0
}

# Core and apps with nothing to update.
nothing_pending() {
    answer_out view_core '[{"instances":[{"id":"loki1","version":"1.0.0","update":"","node_id":1}]}]'
    answer_out view_updates '[]'
}

# count_calls LINE: how many calls are exactly LINE.
count_calls() {
    grep -cFx -- "$1" "$FAKE_DIR/calls.log" || true
}

# No line of the output starts with TEXT.
assert_no_line_starting() {
    local line
    for line in "${lines[@]}"; do
        if [[ "$line" == "$1"* ]]; then
            printf 'a line starts with: %s\n--- output\n%s\n' "$1" "$output" >&2
            return 1
        fi
    done
}

assert_line() {
    local line
    for line in "${lines[@]}"; do
        [ "$line" != "$1" ] || return 0
    done
    printf 'missing line: %s\n--- output\n%s\n' "$1" "$output" >&2
    return 1
}
