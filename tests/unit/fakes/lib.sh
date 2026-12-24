# shellcheck shell=bash
# Shared by the fakes. The test sets FAKE_DIR.
: "${FAKE_DIR:?FAKE_DIR is not set}"

log_call() {
    printf '%s\n' "$*" >> "$FAKE_DIR/calls.log"
}

# A call that no test prepared. The test fails in teardown, even if the script goes on.
refuse() {
    printf '%s\n' "$*" >> "$FAKE_DIR/refused"
    echo "fake: no answer prepared for: $*" >&2
    exit 99
}

# Prints answers/<key> and exits with answers/<key>.rc. Refuses when neither file exists.
answer() {
    local file="$FAKE_DIR/answers/$1"
    shift
    [ -e "$file" ] || [ -e "$file.rc" ] || refuse "$@"
    [ ! -e "$file" ] || cat "$file"
    [ ! -e "$file.rc" ] || exit "$(cat "$file.rc")"
    exit 0
}
