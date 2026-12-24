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

# Prints answers/<key> and exits with answers/<key>.rc. Refuses when no answer file exists.
# answers/<key>.err goes to stderr. answers/<key>.N is for the Nth call of the key only.
answer() {
    local key=$1 file n=0
    shift
    [ ! -e "$FAKE_DIR/count_$key" ] || n=$(cat "$FAKE_DIR/count_$key")
    n=$((n + 1))
    echo "$n" > "$FAKE_DIR/count_$key"
    file=$FAKE_DIR/answers/$key
    if [ -e "$file.$n" ] || [ -e "$file.$n.rc" ] || [ -e "$file.$n.err" ]; then
        file=$file.$n
    fi
    [ -e "$file" ] || [ -e "$file.rc" ] || [ -e "$file.err" ] || refuse "$@"
    [ ! -e "$file" ] || cat "$file"
    [ ! -e "$file.err" ] || cat "$file.err" >&2
    [ ! -e "$file.rc" ] || exit "$(cat "$file.rc")"
    exit 0
}
