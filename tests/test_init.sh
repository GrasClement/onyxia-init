#!/bin/bash
# Tests of init.sh against stubs, in a throwaway HOME.
# shellcheck disable=SC2016  # snippets for other shells are single-quoted on purpose
set -u
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"

INIT="$REPO_DIR/init.sh"
ALL_STUBS=(code-server curl sudo apt-get uv gh pgrep claude runuser chown)

test_dry_run_writes_nothing() {
    local out before after
    sandbox curl sudo apt-get pgrep code-server
    before="$(tree_state "$SB/home")"
    out="$(in_sandbox INIT_CONFIG_REPO=owner/repo INIT_UV_SYNC_DIRS=/nowhere \
        INIT_CLAUDE_PERSIST_DIR="$SB/home/work/persist" bash "$INIT" --dry-run 2>&1)"
    assert_eq "$?" 0 "exit status"
    after="$(tree_state "$SB/home")"
    assert_eq "$after" "$before" "home after a dry run"
    assert_eq "$(find "$SB" -mindepth 1 -maxdepth 1 | wc -l)" 3 "entries in the sandbox"
    assert_contains "$out" "DRY-RUN: download https://astral.sh/uv/install.sh" "uv installer"
    assert_contains "$out" "apt-get install -y gh" "gh install"
    assert_contains "$out" "clone -q https://github.com/owner/repo.git" "clone"
    assert_not_called '^(curl|apt-get|code-server --install)'
}

test_script_read_from_stdin() {
    local out
    sandbox "${ALL_STUBS[@]}"
    out="$(in_sandbox GIT_PERSONAL_ACCESS_TOKEN=dummy bash -s -- --dry-run INIT_SKIP=extensions <"$INIT" 2>&1)"
    assert_eq "$?" 0 "exit status"
    assert_contains "$out" "done, 0 warning(s)" "summary"
    assert_not_called '^code-server'
}

test_full_run_then_idempotent() {
    local first second settings bashrc
    sandbox "${ALL_STUBS[@]}"
    rm "$SB/bin/uv" "$SB/bin/claude" "$SB/bin/gh"
    settings="$SB/home/.local/share/code-server/User/settings.json"
    mkdir -p "$(dirname "$settings")"
    echo '{"editor.fontSize": 20, "[python]": {"editor.formatOnSave": false}}' >"$settings"
    printf '%s\n' '# existing' 'case $- in *i*) ;; *) return ;; esac' >"$SB/home/.bashrc"

    in_sandbox STUB_EXTENSIONS=charliermarsh.ruff GIT_PERSONAL_ACCESS_TOKEN=dummy \
        INIT_UV_VERSION=1.2.3 INIT_CLAUDE_VERSION=4.5.6 INIT_RETRY_DELAY=0 \
        bash "$INIT" --strict >"$SB/out1" 2>&1
    assert_eq "$?" 0 "first run: $(cat "$SB/out1")"

    assert_eq "$(jq '."editor.fontSize"' "$settings")" 20 "existing setting kept"
    assert_eq "$(jq '."[python]"."editor.formatOnSave"' "$settings")" false "nested setting kept"
    assert_eq "$(jq -r '."[python]"."editor.defaultFormatter"' "$settings")" charliermarsh.ruff "nested default added"
    assert_eq "$(jq -r '."workbench.colorTheme"' "$settings")" Monokai "default added"
    assert_not_called 'install-extension charliermarsh.ruff'
    assert_called 'install-extension detachhead.basedpyright'
    assert_called '^curl .*astral.sh/uv/1.2.3/install.sh'
    assert_called '^installer 4.5.6'
    assert_called '^apt-get install -y gh'
    assert_eq "$(in_sandbox git config --global push.autoSetupRemote)" true "git config"

    bashrc="$(cat "$SB/home/.bashrc")"
    assert_eq "$(head -1 "$SB/home/.bashrc")" "# >>> onyxia-init env >>>" "env block comes first"
    assert_contains "$bashrc" "# existing" "bashrc content kept"
    assert_not_contains "$(cat "$SB/home/.config/onyxia-init/env.sh" "$SB/home/.bashrc")" dummy "token value on disk"
    assert_eq "$(in_sandbox GIT_PERSONAL_ACCESS_TOKEN=dummy bash -c '. ~/.config/onyxia-init/env.sh; echo $GH_TOKEN')" \
        dummy "GH_TOKEN from the Git token"
    mkdir -p "$SB/home/.config/gh" && echo login >"$SB/home/.config/gh/hosts.yml"
    assert_eq "$(in_sandbox GIT_PERSONAL_ACCESS_TOKEN=dummy bash -c '. ~/.config/onyxia-init/env.sh; echo "${GH_TOKEN:-unset}"')" \
        unset "a stored gh login wins"
    rm -r "$SB/home/.config/gh"

    first="$(tree_state "$SB/home")"
    in_sandbox STUB_EXTENSIONS=charliermarsh.ruff GIT_PERSONAL_ACCESS_TOKEN=dummy bash "$INIT" --strict >"$SB/out2" 2>&1
    assert_eq "$?" 0 "second run"
    second="$(tree_state "$SB/home")"
    assert_eq "$second" "$first" "home after a second run"
    assert_eq "$(find "$SB" -mindepth 1 -name 'tmp.*' | wc -l)" 0 "temporary files left"
}

test_settings_with_comments_left_untouched() {
    local settings before
    sandbox "${ALL_STUBS[@]}"
    settings="$SB/home/.local/share/code-server/User/settings.json"
    mkdir -p "$(dirname "$settings")"
    printf '{\n  // a comment\n  "editor.fontSize": 20\n}\n' >"$settings"
    before="$(cat "$settings")"
    in_sandbox bash "$INIT" --only settings >"$SB/out" 2>&1
    assert_eq "$?" 0 "exit status without --strict"
    in_sandbox bash "$INIT" --only settings --strict >"$SB/out" 2>&1
    assert_eq "$?" 1 "exit status with --strict"
    assert_contains "$(cat "$SB/out")" "WARN  settings" "warning"
    assert_eq "$(cat "$settings")" "$before" "settings content"
    assert_eq "$(find "$SB" -mindepth 1 \( -name '*.tmp' -o -name 'tmp.*' \) | wc -l)" 0 "temporary files left"
}

test_config_repo() {
    local origin out
    sandbox "${ALL_STUBS[@]}"
    origin="$SB/origin"
    in_sandbox git init -q "$origin"
    echo 'touch "$HOME/installed"' >"$origin/install.sh"
    in_sandbox git -C "$origin" add install.sh
    in_sandbox git -C "$origin" -c user.name=t -c user.email=t commit -qm init

    out="$(in_sandbox bash "$INIT" --only config-repo 2>&1)"
    assert_contains "$out" "SKIP  config-repo" "unset variable"

    in_sandbox INIT_CONFIG_REPO="$origin" bash "$INIT" --only config-repo --strict >"$SB/out" 2>&1
    assert_eq "$?" 0 "clone and install: $(cat "$SB/out")"
    [ -f "$SB/home/installed" ] || fail "installer did not run"
    [ -d "$SB/home/work/origin/.git" ] || fail "default clone directory"

    out="$(in_sandbox INIT_CONFIG_REPO="$origin" INIT_CONFIG_INSTALL=missing.sh bash "$INIT" --only config-repo 2>&1)"
    assert_contains "$out" "missing.sh not found" "missing installer"

    echo 'exit 3' >"$SB/home/work/origin/install.sh"
    out="$(in_sandbox INIT_CONFIG_REPO="$origin" bash "$INIT" --only config-repo 2>&1)"
    assert_contains "$out" "exited with an error" "failing installer"

    out="$(in_sandbox INIT_CONFIG_REPO="$SB/nowhere" INIT_CONFIG_DIR="$SB/home/other" bash "$INIT" --only config-repo 2>&1)"
    assert_contains "$out" "clone failed" "failing clone"
}

test_uv_sync_only_listed_dirs() {
    local out
    sandbox "${ALL_STUBS[@]}"
    mkdir -p "$SB/home/work/a" "$SB/home/work/b" "$SB/home/work/c"
    touch "$SB/home/work/a/pyproject.toml" "$SB/home/work/b/pyproject.toml"

    in_sandbox bash "$INIT" --only uv-sync >/dev/null 2>&1
    assert_not_called '^uv sync'

    in_sandbox bash "$INIT" --only uv-sync --strict "INIT_UV_SYNC_DIRS=$SB/home/work/a" >/dev/null 2>&1
    assert_eq "$?" 0 "exit status"
    assert_called "^uv sync --locked --directory $SB/home/work/a\$"
    assert_not_called "work/b"

    out="$(in_sandbox STUB_UV_RC=1 INIT_UV_SYNC_DIRS="$SB/home/work/a:$SB/home/work/c" bash "$INIT" --only uv-sync --strict 2>&1)"
    assert_eq "$?" 1 "exit status when uv sync fails"
    assert_contains "$out" "WARN  uv sync failed in $SB/home/work/a" "failure reported"
    assert_contains "$out" "no pyproject.toml in $SB/home/work/c" "missing project reported"
}

test_claude_link() {
    local persist out
    sandbox "${ALL_STUBS[@]}"
    persist="$SB/home/work/persist"
    mkdir -p "$SB/home/.claude" "$SB/home/work"
    echo memory >"$SB/home/.claude/note"
    echo '{}' >"$SB/home/.claude.json"

    in_sandbox INIT_CLAUDE_PERSIST_DIR="$persist" bash "$INIT" --only claude-link --strict >"$SB/out" 2>&1
    assert_eq "$?" 0 "first link: $(cat "$SB/out")"
    assert_eq "$(readlink "$SB/home/.claude")" "$persist" ".claude target"
    assert_eq "$(readlink "$SB/home/.claude.json")" "$persist/claude.json" ".claude.json target"
    assert_eq "$(cat "$persist/note")" memory "content moved"

    out="$(in_sandbox INIT_CLAUDE_PERSIST_DIR="$persist" bash "$INIT" --only claude-link --strict 2>&1)"
    assert_contains "$out" "already linked" "second run"

    # A fresh pod: local files exist again, the persisted ones win.
    rm "$SB/home/.claude" "$SB/home/.claude.json"
    mkdir "$SB/home/.claude"
    echo fresh >"$SB/home/.claude/note"
    out="$(in_sandbox STUB_PGREP_RC=0 INIT_CLAUDE_PERSIST_DIR="$persist" bash "$INIT" --only claude-link 2>&1)"
    assert_contains "$out" "claude is running" "refuses to move under a running claude"
    if [ ! -d "$SB/home/.claude" ] || [ -L "$SB/home/.claude" ]; then
        fail ".claude moved under a running claude"
    fi
    in_sandbox INIT_CLAUDE_PERSIST_DIR="$persist" bash "$INIT" --only claude-link --strict >/dev/null 2>&1
    assert_eq "$(cat "$SB/home/.claude/note")" memory "persisted content wins"
    assert_eq "$(cat "$SB"/home/.claude.bak-*/note)" fresh "local content kept as a backup"
    assert_eq "$(readlink "$SB/home/.claude.json")" "$persist/claude.json" ".claude.json relinked"
}

test_root_uses_service_user_and_narrow_chown() {
    local out
    sandbox "${ALL_STUBS[@]}" getent
    rm "$SB/bin/claude"
    mkdir -p "$SB/home/work/a" && touch "$SB/home/work/a/pyproject.toml"
    out="$(in_sandbox GIT_PERSONAL_ACCESS_TOKEN=dummy STUB_UID=0 STUB_USER_HOME="$SB/home" HOME=/root USERNAME=someone \
        INIT_UV_SYNC_DIRS="$SB/home/work/a" bash "$INIT" --strict 2>&1)"
    assert_eq "$?" 0 "exit status: $out"
    assert_contains "$out" "HOME set to $SB/home" "home of the service user"
    assert_called "^runuser -u someone -- env HOME=$SB/home .* uv sync --locked"
    assert_called "^runuser -u someone -- env .* code-server --install-extension"
    assert_called "^chown -h someone:users "
    assert_not_called "^chown .*-R"
    assert_not_called "^chown .* $SB/home( |\$)"
    assert_not_called "^chown .*work"
    [ -f "$SB/home/.config/onyxia-init/env.sh" ] || fail "env.sh not written in the service user's home"
}

test_bad_arguments() {
    sandbox "${ALL_STUBS[@]}"
    in_sandbox bash "$INIT" --nope >/dev/null 2>&1
    assert_eq "$?" 2 "unknown flag"
    in_sandbox bash "$INIT" --only nope >/dev/null 2>&1
    assert_eq "$?" 2 "unknown step"
    in_sandbox bash "$INIT" 'INIT_bad name=x' >/dev/null 2>&1
    assert_eq "$?" 2 "invalid variable"
    assert_eq "$(tree_state "$SB/home")" "dir ." "home untouched"
}

test_gh_without_sudo_warns() {
    local out
    sandbox code-server curl sudo apt-get pgrep
    out="$(in_sandbox STUB_SUDO_RC=1 INIT_RETRY_DELAY=0 bash "$INIT" --only gh --strict 2>&1)"
    assert_eq "$?" 1 "exit status"
    assert_contains "$out" "WARN  gh: installation failed" "warning"
    assert_not_called '^apt-get'
}

run_tests
