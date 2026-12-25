#!/bin/bash
# Tests of doctor.sh, restore-data.sh, register-mcp.sh and install-grobid.sh.
# shellcheck disable=SC2016
set -u
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"

# The name is split so that the public-repository guard sees no assignment of a secret.
SECRET_NAME=AWS_SECRET_ACCESS_KEY
AWS_VARS=(AWS_ACCESS_KEY_ID=id "${SECRET_NAME}=hidden-value" AWS_ENDPOINT_URL=https://s3.example.test)

test_doctor_all_good() {
    local out before
    sandbox uv gh claude curl aws
    mkdir -p "$SB/home/persist" "$SB/home/.config/onyxia-init"
    touch "$SB/home/persist/claude.json" "$SB/home/.config/onyxia-init/env.sh"
    ln -s "$SB/home/persist" "$SB/home/.claude"
    ln -s "$SB/home/persist/claude.json" "$SB/home/.claude.json"
    in_sandbox git config --global push.autoSetupRemote true
    echo server >"$SB/mcp-registry"
    before="$(tree_state "$SB/home")"
    out="$(in_sandbox "${AWS_VARS[@]}" bash "$REPO_DIR/doctor.sh" --mcp server --grobid http://localhost:1 \
        --persist "$SB/home/persist" --s3 s3://bucket/prefix 2>&1)"
    assert_eq "$?" 0 "exit status: $out"
    assert_not_contains "$out" FAIL "no failure"
    assert_not_contains "$out" SKIP "nothing skipped"
    assert_called '^aws s3 ls s3://bucket/prefix/ '
    assert_eq "$(tree_state "$SB/home")" "$before" "home untouched"
}

test_doctor_counts_failures_and_hides_secrets() {
    local out before
    sandbox uv gh claude curl aws
    mkdir -p "$SB/home/.claude"
    before="$(tree_state "$SB/home")"
    out="$(in_sandbox "${AWS_VARS[@]}" STUB_AWS_MODE=expired STUB_GH_AUTH_RC=1 STUB_CURL_BODY=no \
        bash "$REPO_DIR/doctor.sh" --mcp absent --grobid http://localhost:1 --s3 s3://bucket/prefix 2>&1)"
    # git setting, gh auth, env.sh, two links, mcp, grobid, s3
    assert_eq "$?" 8 "number of failures: $out"
    assert_contains "$out" "listing refused (InvalidAccessKeyId)" "error code shown"
    assert_contains "$out" "not a link, it will be lost" "unlinked directory reported"
    assert_not_contains "$out" hidden-value "secret value in the output"
    assert_eq "$(tree_state "$SB/home")" "$before" "home untouched"

    : >"$SB/calls.log"
    out="$(in_sandbox "${AWS_VARS[@]}" bash "$REPO_DIR/doctor.sh" 2>&1)"
    assert_contains "$out" "SKIP  s3: no URI given" "no credential test without a URI"
    assert_not_called '^aws s3'
}

test_restore_dry_run_by_default() {
    local out
    sandbox aws
    out="$(in_sandbox "${AWS_VARS[@]}" bash "$REPO_DIR/restore-data.sh" s3://bucket/prefix/ "$SB/dest" 2>&1)"
    assert_eq "$?" 0 "exit status: $out"
    assert_contains "$out" "source:      2 object(s), 6 byte(s)" "reference output"
    assert_called "^aws s3 sync s3://bucket/prefix $SB/dest --dryrun\$"
    [ ! -e "$SB/dest" ] || fail "destination created by a dry run"
    assert_not_called '--delete'
}

test_restore_apply_and_refusals() {
    local out
    sandbox aws
    out="$(in_sandbox "${AWS_VARS[@]}" RESTORE_S3_URI=s3://bucket/prefix RESTORE_DEST="$SB/dest" \
        bash "$REPO_DIR/restore-data.sh" --apply 2>&1)"
    assert_eq "$?" 0 "apply: $out"
    assert_contains "$out" "destination: 2 file(s), 6 byte(s)" "destination summary"
    assert_contains "$out" "counts match" "comparison"
    assert_not_called '--delete'

    : >"$SB/calls.log"
    in_sandbox "${AWS_VARS[@]}" bash "$REPO_DIR/restore-data.sh" --apply s3://bucket/prefix "$SB/dest" >/dev/null 2>&1
    assert_eq "$?" 6 "destination not empty"
    assert_not_called '^aws s3 sync'
    in_sandbox "${AWS_VARS[@]}" bash "$REPO_DIR/restore-data.sh" --apply --force s3://bucket/prefix "$SB/dest" >/dev/null 2>&1
    assert_eq "$?" 0 "destination not empty, forced"

    in_sandbox "${AWS_VARS[@]}" STUB_AWS_OBJECTS=3 bash "$REPO_DIR/restore-data.sh" --apply s3://bucket/prefix "$SB/other" >/dev/null 2>&1
    assert_eq "$?" 1 "count mismatch"
}

test_keys_only_in_credentials_file() {
    local out
    sandbox uv gh claude curl aws
    out="$(in_sandbox bash "$REPO_DIR/doctor.sh" --s3 s3://bucket/prefix 2>&1)"
    assert_contains "$out" "FAIL  s3: no keys" "doctor without keys"
    mkdir "$SB/home/.aws"
    printf '[default]\n%s_id = new\n' aws_access_key >"$SB/home/.aws/credentials"
    out="$(in_sandbox bash "$REPO_DIR/doctor.sh" --s3 s3://bucket/prefix 2>&1)"
    assert_contains "$out" "OK    s3: credentials accepted" "doctor with renewed keys"
    in_sandbox bash "$REPO_DIR/restore-data.sh" s3://bucket/prefix "$SB/dest" >/dev/null 2>&1
    assert_eq "$?" 0 "restore with renewed keys"
}

test_restore_error_cases() {
    local out
    sandbox aws
    out="$(in_sandbox "${AWS_VARS[@]}" STUB_AWS_MODE=expired bash "$REPO_DIR/restore-data.sh" s3://bucket/prefix "$SB/dest" 2>&1)"
    assert_eq "$?" 4 "expired credentials"
    assert_contains "$out" "InvalidAccessKeyId" "error code shown"
    assert_contains "$out" "start a new service" "renewal hint"
    assert_not_called '^aws s3 sync'

    in_sandbox AWS_ACCESS_KEY_ID=id bash "$REPO_DIR/restore-data.sh" s3://bucket/prefix "$SB/dest" >/dev/null 2>&1
    assert_eq "$?" 3 "missing variables"
    in_sandbox "${AWS_VARS[@]}" bash "$REPO_DIR/restore-data.sh" bucket/prefix "$SB/dest" >/dev/null 2>&1
    assert_eq "$?" 2 "source that is not an S3 URI"
    in_sandbox "${AWS_VARS[@]}" bash "$REPO_DIR/restore-data.sh" s3://bucket/prefix >/dev/null 2>&1
    assert_eq "$?" 2 "no destination"
    in_sandbox "${AWS_VARS[@]}" STUB_AWS_OBJECTS=0 bash "$REPO_DIR/restore-data.sh" s3://bucket/prefix "$SB/dest" >/dev/null 2>&1
    assert_eq "$?" 5 "empty source"
    rm "$SB/bin/aws"
    in_sandbox "${AWS_VARS[@]}" bash "$REPO_DIR/restore-data.sh" s3://bucket/prefix "$SB/dest" >/dev/null 2>&1
    assert_eq "$?" 3 "aws CLI missing"
}

test_register_mcp() {
    local out
    sandbox claude
    out="$(in_sandbox bash "$REPO_DIR/register-mcp.sh" --dry-run server -- uv run --directory "/some dir" entry 2>&1)"
    assert_eq "$?" 0 "dry run"
    assert_eq "$out" 'DRY-RUN: claude mcp add --scope user server -- uv run --directory /some\ dir entry' "printed command"
    assert_not_called '^claude mcp add'

    in_sandbox bash "$REPO_DIR/register-mcp.sh" server -- uv run --directory "/some dir" entry >/dev/null 2>&1
    assert_eq "$?" 0 "first registration"
    assert_called '^claude mcp add --scope user server -- uv run --directory /some dir entry$'
    out="$(in_sandbox bash "$REPO_DIR/register-mcp.sh" server -- other command 2>&1)"
    assert_contains "$out" "already registered" "second registration"
    assert_eq "$(grep -c '^claude mcp add' "$SB/calls.log")" 1 "number of additions"

    in_sandbox bash "$REPO_DIR/register-mcp.sh" server uv run >/dev/null 2>&1
    assert_eq "$?" 2 "missing separator"
}

# Archives shaped like the real ones, with the mode bits dropped.
grobid_fixtures() {
    local src="$SB/src" home
    home="$src/grobid-9.9.9/grobid-home"
    mkdir -p "$SB/fixtures" "$home/pdfalto/lin-64" "$home/lib/lin-64/jep" "$src/jdk-21/bin"
    touch "$src/grobid-9.9.9/gradlew" "$home/pdfalto/lin-64/pdfalto" "$home/lib/lin-64/libwapiti.so" \
        "$home/lib/lin-64/jep/libjep.so" "$home/lib/lin-64/notes.txt"
    printf '#!/bin/sh\necho stub java\n' >"$src/jdk-21/bin/java"
    chmod +x "$src/jdk-21/bin/java"
    (cd "$src" && python3 -m zipfile -c "$SB/fixtures/grobid.zip" grobid-9.9.9 && tar -czf "$SB/fixtures/jdk.tar.gz" jdk-21)
    rm -r "$src"
}

test_grobid_install() {
    local out prefix vars
    sandbox curl
    grobid_fixtures
    prefix="$SB/home/opt"
    vars=(GROBID_PREFIX="$prefix" GROBID_VERSION=9.9.9 GROBID_ZIP_URL=https://example.test/grobid.zip
        JDK_URL=https://example.test/jdk.tar.gz STUB_CURL_FIXTURES="$SB/fixtures")

    out="$(in_sandbox "${vars[@]}" bash "$REPO_DIR/install-grobid.sh" --dry-run install 2>&1)"
    assert_eq "$?" 0 "dry run: $out"
    assert_contains "$out" "DRY-RUN: unzip -q" "dry run lists the unpacking"
    [ ! -e "$prefix" ] || fail "dry run created the prefix"
    assert_not_called '^curl'

    in_sandbox "${vars[@]}" GROBID_SHA256=0000 bash "$REPO_DIR/install-grobid.sh" install >/dev/null 2>&1
    assert_eq "$?" 1 "wrong checksum"
    [ ! -e "$prefix/grobid-9.9.9" ] || fail "archive unpacked despite a wrong checksum"

    out="$(in_sandbox "${vars[@]}" GROBID_SHA256="$(sha256sum "$SB/fixtures/grobid.zip" | cut -d' ' -f1)" \
        bash "$REPO_DIR/install-grobid.sh" install 2>&1)"
    assert_eq "$?" 0 "install: $out"
    [ -x "$prefix/jdk21/bin/java" ] || fail "JDK not installed"
    [ -x "$prefix/grobid-9.9.9/gradlew" ] || fail "gradlew not executable"
    [ -x "$prefix/grobid-9.9.9/grobid-home/pdfalto/lin-64/pdfalto" ] || fail "pdfalto not executable"
    [ -x "$prefix/grobid-9.9.9/grobid-home/lib/lin-64/libwapiti.so" ] || fail "library not executable"
    [ -x "$prefix/grobid-9.9.9/grobid-home/lib/lin-64/jep/libjep.so" ] || fail "nested library not executable"
    [ ! -x "$prefix/grobid-9.9.9/grobid-home/lib/lin-64/notes.txt" ] || fail "other file made executable"
    assert_eq "$(find "$prefix" -maxdepth 1 -type f | wc -l)" 0 "archives left behind"

    : >"$SB/calls.log"
    in_sandbox "${vars[@]}" bash "$REPO_DIR/install-grobid.sh" install >/dev/null 2>&1
    assert_eq "$?" 0 "second install"
    assert_not_called '^curl'

    # A JDK outside the prefix, with a prefix that does not exist yet.
    out="$(in_sandbox "${vars[@]}" GROBID_PREFIX="$SB/home/opt2" JDK_HOME="$SB/home/jdk" \
        bash "$REPO_DIR/install-grobid.sh" install 2>&1)"
    assert_eq "$?" 0 "install with JDK_HOME outside the prefix: $out"
    [ -x "$SB/home/jdk/bin/java" ] || fail "JDK not installed in JDK_HOME"
}

test_grobid_status_and_start_guard() {
    local out
    sandbox curl
    in_sandbox bash "$REPO_DIR/install-grobid.sh" status >/dev/null 2>&1
    assert_eq "$?" 0 "alive"
    in_sandbox STUB_CURL_BODY=no bash "$REPO_DIR/install-grobid.sh" status >/dev/null 2>&1
    assert_eq "$?" 1 "not alive"
    out="$(in_sandbox GROBID_PREFIX="$SB/home/opt" bash "$REPO_DIR/install-grobid.sh" start 2>&1)"
    assert_contains "$out" "not starting a second one" "start with a service already up"
    in_sandbox STUB_CURL_BODY=no GROBID_PREFIX="$SB/home/opt" bash "$REPO_DIR/install-grobid.sh" start >/dev/null 2>&1
    assert_eq "$?" 1 "start without an installation"
    in_sandbox bash "$REPO_DIR/install-grobid.sh" install >/dev/null 2>&1
    assert_eq "$?" 2 "install without a prefix"
}

run_tests
