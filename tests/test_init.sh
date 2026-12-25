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

test_platform_git_profile_and_renewed_s3_keys() {
    local env_sh='. ~/.config/onyxia-init/env.sh'
    sandbox "${ALL_STUBS[@]}"
    # Hosts as arguments: check-public.sh would take the whole URL for an e-mail address.
    printf 'https://u:%s@%s\n' other gitlab.com dummy_tok github.com >"$SB/home/.git-credentials"
    in_sandbox bash "$INIT" --only gh,shell-env --strict >"$SB/out" 2>&1
    assert_eq "$?" 0 "no gh warning with a stored Git profile"
    assert_eq "$(in_sandbox bash -c "$env_sh"'; echo $GH_TOKEN')" dummy_tok "GH_TOKEN from the Git profile"
    assert_eq "$(in_sandbox GIT_PERSONAL_ACCESS_TOKEN=pat bash -c "$env_sh"'; echo $GH_TOKEN')" pat "the variable wins"
    printf 'https://u:%s@%s\n' other gitlab.com >"$SB/home/.git-credentials"
    assert_eq "$(in_sandbox bash -c "$env_sh"'; echo "${GH_TOKEN-unset}"')" unset "another forge is not used"
    assert_eq "$(in_sandbox AWS_ACCESS_KEY_ID=pod bash -c "$env_sh"'; echo "${AWS_ACCESS_KEY_ID-unset}"')" pod "pod keys kept"
    mkdir "$SB/home/.aws"
    printf '[default]\n%s_id = new\n' aws_access_key >"$SB/home/.aws/credentials"
    assert_eq "$(in_sandbox AWS_ACCESS_KEY_ID=pod \
        bash -c "$env_sh"'; echo "${AWS_ACCESS_KEY_ID-unset}"')" unset "renewed keys win"
}

test_gh_without_sudo_warns() {
    local out
    sandbox code-server curl sudo apt-get pgrep
    out="$(in_sandbox STUB_SUDO_RC=1 INIT_RETRY_DELAY=0 bash "$INIT" --only gh --strict 2>&1)"
    assert_eq "$?" 1 "exit status"
    assert_contains "$out" "WARN  gh: installation failed" "warning"
    assert_not_called '^apt-get'
}

test_profile_step_lists() {
    local out
    sandbox "${ALL_STUBS[@]}"
    out="$(in_sandbox bash "$INIT" --dry-run 2>&1)"
    assert_contains "$out" "profile claude: settings extensions uv git gh shell-env claude claude-link config-repo uv-sync ownership" "default profile"
    out="$(in_sandbox INIT_PROFILE=none bash "$INIT" --dry-run 2>&1)"
    assert_contains "$out" "profile none: settings extensions uv git gh shell-env uv-sync ownership" "none"
    out="$(in_sandbox bash "$INIT" --dry-run INIT_PROFILE=albert 2>&1)"
    assert_contains "$out" "profile albert: settings extensions uv git gh shell-env opencode albert albert-vscode uv-sync ownership" "albert"
    out="$(in_sandbox bash "$INIT" --dry-run INIT_PROFILE=albert --only gh,claude 2>&1)"
    assert_contains "$out" "SKIP  claude: not part of profile albert" "--only outside the profile"
    in_sandbox INIT_PROFILE=nope bash "$INIT" --dry-run >"$SB/out" 2>&1
    assert_eq "$?" 2 "unknown profile"
    assert_contains "$(cat "$SB/out")" "unknown profile 'nope'" "unknown profile message"
}

test_profile_none_never_touches_claude() {
    local out
    sandbox "${ALL_STUBS[@]}"
    rm "$SB/bin/claude"
    out="$(in_sandbox INIT_PROFILE=none INIT_CLAUDE_PERSIST_DIR="$SB/home/work/persist" INIT_CONFIG_REPO=owner/repo \
        ALBERT_API_KEY=dummy bash "$INIT" --dry-run 2>&1)"
    assert_eq "$?" 0 "dry run"
    assert_not_contains "$out" ".claude" "dry run mentions ~/.claude"
    assert_not_contains "$out" "claude.ai" "dry run downloads Claude Code"
    assert_not_contains "$out" "opencode" "dry run mentions OpenCode"
    assert_not_contains "$out" "owner/repo" "dry run clones the configuration repository"

    in_sandbox INIT_PROFILE=none INIT_CLAUDE_PERSIST_DIR="$SB/home/work/persist" INIT_CONFIG_REPO=owner/repo \
        GIT_PERSONAL_ACCESS_TOKEN=dummy ALBERT_API_KEY=dummy bash "$INIT" --strict >"$SB/out" 2>&1
    assert_eq "$?" 0 "real run: $(cat "$SB/out")"
    if [ -e "$SB/home/.claude" ] || [ -L "$SB/home/.claude" ] || [ -e "$SB/home/.claude.json" ]; then
        fail "\$HOME/.claude or \$HOME/.claude.json created"
    fi
    [ ! -e "$SB/home/work" ] || fail "persistent or clone directory created"
    [ ! -e "$SB/home/.config/opencode" ] || fail "OpenCode configuration written"
    assert_not_called 'claude\.ai|opencode|anthropic\.claude-code|clone'
    assert_called 'install-extension charliermarsh.ruff'
}

test_profile_albert_without_key_skips() {
    local out
    sandbox "${ALL_STUBS[@]}"
    out="$(in_sandbox INIT_PROFILE=albert bash "$INIT" --dry-run 2>&1)"
    assert_eq "$?" 0 "exit status"
    assert_contains "$out" "SKIP  albert: ALBERT_API_KEY is not set" "skip message"
    assert_contains "$out" "DRY-RUN: download https://opencode.ai/v2/install and run it with bash --no-modify-path" "OpenCode still installed"
    assert_contains "$out" "SKIP  albert-vscode: INIT_ALBERT_VSCODE is not 1" "VS Code part is opt-in"
    assert_not_contains "$out" "claude" "claude steps"
    assert_not_contains "$out" "anthropic.claude-code" "Claude Code extension"
}

test_profile_albert_config() {
    local file out
    sandbox "${ALL_STUBS[@]}"
    file="$SB/home/.config/opencode/opencode.json"
    out="$(in_sandbox ALBERT_API_KEY=dummy-albert-key bash "$INIT" --dry-run --only albert INIT_PROFILE=albert 2>&1)"
    assert_contains "$out" "model albert/deepseek-v4-flash" "dry run"
    [ -e "$file" ] && fail "dry run wrote $file"

    in_sandbox ALBERT_API_KEY=dummy-albert-key INIT_OPENCODE_VERSION=1.2.3 \
        bash "$INIT" --only opencode,albert --strict INIT_PROFILE=albert >"$SB/out" 2>&1
    assert_eq "$?" 0 "first run: $(cat "$SB/out")"
    assert_called '^curl .*opencode.ai/v2/install'
    assert_called '^installer --no-modify-path --version 1.2.3$'
    assert_eq "$(stat -c %a "$file")" 600 "mode of $file"
    assert_not_contains "$(cat "$file")" dummy-albert-key "key value on disk"
    assert_eq "$(jq -r '.providers.albert.env[0]' "$file")" ALBERT_API_KEY "key read from the environment"
    assert_eq "$(jq -r '.providers.albert.settings.baseURL' "$file")" "https://albert.api.etalab.gouv.fr/v1" "base URL"
    assert_eq "$(jq -r '.providers.albert.package' "$file")" "@opencode/ai/providers/openai-compatible" "package"
    assert_eq "$(jq -r '.model' "$file")" albert/deepseek-v4-flash "default model"
    assert_eq "$(jq -r '.providers.albert.models | keys | join(",")' "$file")" "deepseek-v4-flash,gpt-oss-120b" "models"
    assert_eq "$(find "$REPO_DIR" -newer "$SB/calls.log" -type f -not -path '*/.git/*')" "" "files written in the repository"

    # A value the user changed is kept; a second run changes nothing.
    jq '.model = "albert/gpt-oss-120b"' "$file" >"$SB/edited" && cat "$SB/edited" >"$file"
    in_sandbox ALBERT_API_KEY=dummy-albert-key INIT_ALBERT_MODEL=other bash "$INIT" --only albert --strict INIT_PROFILE=albert >"$SB/out" 2>&1
    assert_eq "$?" 0 "second run"
    assert_eq "$(jq -r '.model' "$file")" albert/gpt-oss-120b "user value kept"
    assert_eq "$(jq -r '.providers.albert.models | has("other")' "$file")" true "INIT_ALBERT_MODEL added to the models"
}

test_profile_albert_wins_over_platform_model() {
    local platform out
    sandbox "${ALL_STUBS[@]}"
    platform="$SB/home/.config/opencode/opencode.jsonc"
    mkdir -p "$(dirname "$platform")"
    echo '{"model": "Platform/m", "provider": {"Platform": {"options": {"apiKey": "k"}}}}' >"$platform"
    out="$(in_sandbox ALBERT_API_KEY=dummy bash "$INIT" --dry-run --only albert INIT_PROFILE=albert 2>&1)"
    assert_contains "$out" "remove the default model" "dry run"
    assert_eq "$(jq -r .model "$platform")" Platform/m "dry run changes nothing"
    in_sandbox ALBERT_API_KEY=dummy bash "$INIT" --only albert --strict INIT_PROFILE=albert >"$SB/out" 2>&1
    assert_eq "$?" 0 "run: $(cat "$SB/out")"
    assert_eq "$(jq -r 'has("model")' "$platform")" false "platform default model removed"
    assert_eq "$(jq -r '.provider.Platform.options.apiKey' "$platform")" k "platform provider kept"
    out="$(in_sandbox ALBERT_API_KEY=dummy bash "$INIT" --only albert --strict INIT_PROFILE=albert 2>&1)"
    assert_not_contains "$out" "removed" "second run changes nothing"
}

test_profile_datalab() {
    local out before
    sandbox "${ALL_STUBS[@]}"
    out="$(in_sandbox INIT_PROFILE=datalab bash "$INIT" --dry-run 2>&1)"
    assert_contains "$out" "profile datalab: settings extensions uv git gh shell-env opencode datalab uv-sync ownership" "steps"
    out="$(in_sandbox INIT_PROFILE=datalab bash "$INIT" --only datalab --strict 2>&1)"
    assert_eq "$?" 1 "no platform configuration"
    assert_contains "$out" "enable 'AI Assistant'" "hint"
    mkdir -p "$SB/home/.config/opencode"
    echo '{"model": "Platform/m"}' >"$SB/home/.config/opencode/opencode.jsonc"
    before="$(tree_state "$SB/home")"
    in_sandbox INIT_PROFILE=datalab bash "$INIT" --only datalab --strict >/dev/null 2>&1
    assert_eq "$?" 0 "platform configuration present"
    assert_eq "$(tree_state "$SB/home")" "$before" "nothing written"
}

test_profile_extensions() {
    sandbox "${ALL_STUBS[@]}"
    in_sandbox bash "$INIT" --only extensions >/dev/null 2>&1
    assert_called 'install-extension anthropic.claude-code'
    : >"$SB/calls.log"
    in_sandbox INIT_PROFILE=albert INIT_ALBERT_VSCODE=1 bash "$INIT" --only extensions,albert-vscode --strict >"$SB/out" 2>&1
    assert_eq "$?" 0 "albert extensions: $(cat "$SB/out")"
    assert_not_called 'install-extension anthropic.claude-code'
    assert_called 'install-extension sst-dev.opencode$'
}

run_tests
