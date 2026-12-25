#!/bin/bash
# Init script for Onyxia VSCode (code-server) services.
#
# Onyxia runs it at each service start as:  curl <url> | bash -s -- $PERSONAL_INIT_ARGS
# so it is one self-contained file, safe to re-run, and it reads every name and
# path from the environment or from KEY=VALUE arguments. It holds no secret:
# tokens stay in the variables the platform injects.
#
# Usage: init.sh [--dry-run] [--strict] [--only STEPS] [--skip STEPS] [INIT_NAME=VALUE ...]
# See --help for the profiles, steps and variables.
set -uo pipefail

usage() {
    cat <<'EOF'
Usage: init.sh [--dry-run] [--strict] [--only STEPS] [--skip STEPS] [INIT_NAME=VALUE ...]

  --dry-run      print what would be done, change nothing (also INIT_DRY_RUN=1)
  --strict       exit 1 when a step warned (default: always exit 0)
  --only STEPS   run only these steps (comma-separated)
  --skip STEPS   skip these steps (comma-separated, also INIT_SKIP)
  INIT_NAME=VALUE  same as exporting the variable; values cannot contain spaces
                   when they come from the Onyxia "init script arguments" field

Profiles (INIT_PROFILE, default: claude) choose the steps; --only and --skip
then narrow that list:
  none     dev tools only: settings extensions uv git gh shell-env uv-sync ownership
  claude   none + claude claude-link config-repo
  albert   none + opencode albert albert-vscode
  datalab  none + opencode datalab (the models of the platform, no key to provide)

Steps, in order:
  settings     code-server user settings: defaults fill absent keys only
  extensions   code-server extensions            INIT_EXTENSIONS (space-separated ids)
  uv           install uv when missing           INIT_UV_VERSION
  git          git push.autoSetupRemote
  gh           install gh when missing (apt)
  shell-env    ~/.config/onyxia-init/env.sh (PATH, GH_TOKEN) sourced from ~/.bashrc
  claude       install Claude Code when missing  INIT_CLAUDE_VERSION
  claude-link  link ~/.claude and ~/.claude.json into INIT_CLAUDE_PERSIST_DIR
  config-repo  clone INIT_CONFIG_REPO into INIT_CONFIG_DIR, run INIT_CONFIG_INSTALL
  opencode     install OpenCode when missing     INIT_OPENCODE_VERSION
  albert       OpenCode provider for Albert API  ALBERT_API_KEY (read from the
               environment, never written), INIT_ALBERT_MODEL, INIT_ALBERT_BASE_URL
  albert-vscode  OpenCode extension for code-server  INIT_ALBERT_VSCODE=1
  datalab      check that the platform configured OpenCode for its own models
  uv-sync      uv sync --locked in each of INIT_UV_SYNC_DIRS (colon-separated)
  ownership    as root only: give the files written here back to $USERNAME

Steps whose variable is unset are skipped.
EOF
}

STEPS="settings extensions uv git gh shell-env claude claude-link config-repo opencode albert albert-vscode datalab uv-sync ownership"
COMMON_STEPS="settings extensions uv git gh shell-env uv-sync ownership"
PROFILE="${INIT_PROFILE:-claude}"
PROFILE_STEPS=""
DRY_RUN="${INIT_DRY_RUN:-0}"
STRICT=0
ONLY=""
SKIP="${INIT_SKIP:-}"
WARNINGS=0
CHOWN_PATHS=()
TARGET_USER=""

info() { echo "[init] $*"; }
ok() { echo "[init] OK    $*"; }
skip() { echo "[init] SKIP  $*"; }
warn() {
    echo "[init] WARN  $*" >&2
    WARNINGS=$((WARNINGS + 1))
}

is_dry() { [ "$DRY_RUN" = 1 ]; }
is_root() { [ "$(id -u)" -eq 0 ]; }

# Runs a command, or prints it under --dry-run. stdin is closed on purpose:
# this script itself may be arriving on stdin.
run() {
    if is_dry; then
        printf '[init] DRY-RUN:'
        printf ' %q' "$@"
        echo
    else
        "$@" </dev/null
    fi
}

# Runs a command as the service user when the script runs as root.
as_user() {
    if [ -n "$TARGET_USER" ]; then
        run runuser -u "$TARGET_USER" -- env "HOME=$HOME" "PATH=$PATH" "$@"
    else
        run "$@"
    fi
}

as_root() {
    if is_root; then
        run "$@"
    elif sudo -n true 2>/dev/null; then
        run sudo -n "$@"
    else
        return 1
    fi
}

# profile_steps NAME: the steps of a profile, in STEPS order; fails for an unknown name.
profile_steps() {
    local extra step out=""
    case "$1" in
        none) extra="" ;;
        claude) extra="claude claude-link config-repo" ;;
        albert) extra="opencode albert albert-vscode" ;;
        datalab) extra="opencode datalab" ;;
        *) return 1 ;;
    esac
    for step in $STEPS; do
        case " $COMMON_STEPS $extra " in *" $step "*) out="$out $step" ;; esac
    done
    echo "${out# }"
}

in_profile() {
    case " $PROFILE_STEPS " in *" $1 "*) return 0 ;; esac
    return 1
}

want() {
    case ",$SKIP," in *",$1,"*) return 1 ;; esac
    if ! in_profile "$1"; then
        case ",$ONLY," in *",$1,"*) skip "$1: not part of profile $PROFILE" ;; esac
        return 1
    fi
    [ -z "$ONLY" ] && return 0
    case ",$ONLY," in *",$1,"*) return 0 ;; esac
    return 1
}

check_step_names() {
    local name
    for name in ${1//,/ }; do
        case " $STEPS " in
            *" $name "*) ;;
            *)
                echo "init.sh: unknown step '$name' (steps: $STEPS)" >&2
                exit 2
                ;;
        esac
    done
}

# Downloads a script to a temporary file, then runs it: fetch_run URL INTERPRETER [ARGS...]
fetch_run() {
    local url="$1" interpreter="$2" tmp rc
    shift 2
    if is_dry; then
        echo "[init] DRY-RUN: download $url and run it with $interpreter $*"
        return 0
    fi
    tmp="$(mktemp)" || return 1
    if curl -fsSL "$url" -o "$tmp" </dev/null; then
        chmod 644 "$tmp"
        as_user "$interpreter" "$tmp" "$@"
        rc=$?
    else
        rc=1
    fi
    rm -f "$tmp"
    return "$rc"
}

# ---------------------------------------------------------------------------

step_settings() {
    local dir="${HOME}/.local/share/code-server/User"
    local file="${dir}/settings.json"
    local defaults tmp
    if ! command -v jq >/dev/null; then
        warn "settings: jq not found, settings left untouched"
        return
    fi
    read -r -d '' defaults <<'JSON' || true
{
    "workbench.colorTheme": "Monokai",
    "workbench.iconTheme": "vscode-icons",
    "workbench.startupEditor": "none",
    "workbench.editorAssociations": { "*.ipynb": "jupyter-notebook" },
    "editor.rulers": [88, 100],
    "editor.fontSize": 14,
    "editor.unicodeHighlight.nonBasicASCII": false,
    "diffEditor.ignoreTrimWhitespace": true,
    "files.trimTrailingWhitespace": true,
    "files.insertFinalNewline": true,
    "terminal.integrated.fontSize": 13,
    "terminal.integrated.defaultProfile.linux": "bash",
    "python.defaultInterpreterPath": "${workspaceFolder}/.venv/bin/python",
    "python.terminal.activateEnvironment": true,
    "python.terminal.activateEnvInCurrentTerminal": true,
    "python.createEnvironment.trigger": "off",
    "notebook.formatOnCellExecution": true,
    "notebook.defaultFormatter": "charliermarsh.ruff",
    "jupyter.widgetScriptSources": ["jsdelivr.com", "unpkg.com"],
    "basedpyright.analysis.typeCheckingMode": "standard",
    "path-intellisense.autoSlashAfterDirectory": true,
    "git.autofetch": true,
    "git.confirmSync": false,
    "git.enableSmartCommit": true,
    "extensions.ignoreRecommendations": true,
    "telemetry.telemetryLevel": "off",
    "security.workspace.trust.enabled": false,
    "[python]": {
        "editor.defaultFormatter": "charliermarsh.ruff",
        "editor.formatOnSave": true,
        "editor.codeActionsOnSave": {
            "source.fixAll.ruff": "explicit",
            "source.organizeImports.ruff": "explicit"
        }
    }
}
JSON
    if is_dry; then
        echo "[init] DRY-RUN: fill absent keys of $file with the defaults"
        return
    fi
    mkdir -p "$dir"
    [ -s "$file" ] || echo "{}" >"$file"
    CHOWN_PATHS+=("${HOME}/.local" "${HOME}/.local/share" "${HOME}/.local/share/code-server" "$dir" "$file")
    tmp="$(mktemp)" || {
        warn "settings: mktemp failed"
        return
    }
    # '$defaults * .' is a recursive merge where the existing file wins.
    if jq --argjson defaults "$defaults" '$defaults * .' "$file" >"$tmp" 2>/dev/null; then
        if cmp -s "$tmp" "$file"; then
            ok "settings: already up to date"
        else
            cat "$tmp" >"$file"
            ok "settings: defaults added to $file"
        fi
    else
        warn "settings: $file is not plain JSON (comments?), left untouched"
    fi
    rm -f "$tmp"
}

step_extensions() {
    local installed ext failed=0
    local defaults="charliermarsh.ruff detachhead.basedpyright christian-kohler.path-intellisense ms-python.python ms-toolsai.jupyter tamasfe.even-better-toml vscode-icons-team.vscode-icons yzhang.markdown-all-in-one bierner.markdown-mermaid"
    [ "$PROFILE" = claude ] && defaults="$defaults anthropic.claude-code"
    local wanted="${INIT_EXTENSIONS:-$defaults}"
    if ! command -v code-server >/dev/null; then
        skip "extensions: code-server not found"
        return
    fi
    # code-server uses Open VSX: some Microsoft extensions do not exist there.
    installed="$(code-server --list-extensions 2>/dev/null </dev/null || true)"
    for ext in $wanted; do
        grep -qixF -- "$ext" <<<"$installed" && continue
        if ! as_user code-server --install-extension "$ext"; then
            warn "extensions: could not install $ext"
            failed=1
        fi
    done
    [ "$failed" = 0 ] && ok "extensions"
}

step_uv() {
    local url="https://astral.sh/uv/install.sh"
    if command -v uv >/dev/null; then
        ok "uv: present"
        return
    fi
    [ -n "${INIT_UV_VERSION:-}" ] && url="https://astral.sh/uv/${INIT_UV_VERSION}/install.sh"
    if fetch_run "$url" sh; then
        ok "uv: installed"
    else
        warn "uv: installation failed ($url)"
    fi
}

step_git() {
    if [ "$(git config --global --get push.autoSetupRemote 2>/dev/null)" = true ]; then
        ok "git: push.autoSetupRemote already set"
    elif as_user git config --global push.autoSetupRemote true; then
        ok "git: push.autoSetupRemote set"
    else
        warn "git: could not write the global configuration"
    fi
}

step_gh() {
    local log attempt
    if ! command -v gh >/dev/null; then
        log="$(mktemp)" || log=/dev/null
        for attempt in 1 2; do
            if as_root env DEBIAN_FRONTEND=noninteractive apt-get update >"$log" 2>&1 &&
                as_root env DEBIAN_FRONTEND=noninteractive apt-get install -y gh >>"$log" 2>&1; then
                break
            fi
            [ "$attempt" = 1 ] && ! is_dry && sleep "${INIT_RETRY_DELAY:-10}"
        done
        if is_dry; then
            cat "$log"
            rm -f "$log"
        elif command -v gh >/dev/null; then
            rm -f "$log"
            ok "gh: installed"
        else
            warn "gh: installation failed (needs root or passwordless sudo), see $log"
            return
        fi
    else
        ok "gh: present"
    fi
    if [ -z "${GH_TOKEN:-}${GIT_PERSONAL_ACCESS_TOKEN:-}" ] &&
        ! grep -qs '@github\.com' "${HOME}/.git-credentials" &&
        [ ! -s "${XDG_CONFIG_HOME:-$HOME/.config}/gh/hosts.yml" ]; then
        warn "gh: no Git token injected by the platform and no stored login: run 'gh auth login'"
    fi
}

ENV_BEGIN="# >>> onyxia-init env >>>"
ENV_END="# <<< onyxia-init env <<<"
COMPLETION_MARK="# onyxia-init: gh completion"

step_shell_env() {
    local dir="${HOME}/.config/onyxia-init"
    local env_file="${dir}/env.sh"
    local bashrc="${HOME}/.bashrc"
    local tmp
    if is_dry; then
        echo "[init] DRY-RUN: write $env_file and source it from $bashrc"
        return
    fi
    mkdir -p "$dir"
    CHOWN_PATHS+=("${HOME}/.config" "$dir" "$env_file" "$bashrc")
    cat >"$env_file" <<'EOF'
# Written by onyxia-init (init.sh) at each service start: edits are lost.
# Sourced from ~/.bashrc. A script that needs it can source it itself, or be
# started with BASH_ENV pointing at this file.
case ":${PATH}:" in
    *":${HOME}/.local/bin:"*) ;;
    *) export PATH="${HOME}/.local/bin:${PATH}" ;;
esac
# OpenCode installs itself there (albert profile).
if [ -d "${HOME}/.opencode/bin" ]; then
    case ":${PATH}:" in
        *":${HOME}/.opencode/bin:"*) ;;
        *) export PATH="${HOME}/.opencode/bin:${PATH}" ;;
    esac
fi
# gh without 'gh auth login': reuse the Git token of the platform, unless
# GH_TOKEN is already set or a gh login is stored (a stored login wins). Onyxia
# gives it as a variable, or as a Git profile stored in ~/.git-credentials.
if [ -z "${GH_TOKEN:-}" ] && [ ! -s "${XDG_CONFIG_HOME:-$HOME/.config}/gh/hosts.yml" ]; then
    if [ -n "${GIT_PERSONAL_ACCESS_TOKEN:-}" ]; then
        export GH_TOKEN="${GIT_PERSONAL_ACCESS_TOKEN}"
    elif [ -r "${HOME}/.git-credentials" ]; then
        GH_TOKEN="$(sed -n 's#^https://[^:/@]*:\([^@]*\)@github\.com/*$#\1#p' "${HOME}/.git-credentials" | head -n 1)"
        if [ -n "$GH_TOKEN" ]; then export GH_TOKEN; else unset GH_TOKEN; fi
    fi
fi
# S3 keys renewed by hand in ~/.aws/credentials win over the ones the pod was
# started with, which expire (that file does not survive the pod).
if grep -qs '^aws_access_key_id' "${HOME}/.aws/credentials"; then
    unset AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN
fi
EOF
    [ -f "$bashrc" ] || : >"$bashrc"
    if ! grep -qF -- "$ENV_BEGIN" "$bashrc"; then
        # Prepended, so that it comes before the "not interactive: return" guard.
        tmp="$(mktemp)" || {
            warn "shell-env: mktemp failed"
            return
        }
        {
            echo "$ENV_BEGIN"
            # shellcheck disable=SC2016  # written literally, expanded by the shell that sources it
            echo '[ -r "$HOME/.config/onyxia-init/env.sh" ] && . "$HOME/.config/onyxia-init/env.sh"'
            echo "$ENV_END"
            cat "$bashrc"
        } >"$tmp"
        cat "$tmp" >"$bashrc"
        rm -f "$tmp"
    fi
    if ! grep -qF -- "$COMPLETION_MARK" "$bashrc"; then
        {
            echo "$COMPLETION_MARK"
            # shellcheck disable=SC2016
            echo 'command -v gh >/dev/null 2>&1 && eval "$(gh completion -s bash)"'
        } >>"$bashrc"
    fi
    ok "shell-env: $env_file"
}

step_claude() {
    if command -v claude >/dev/null; then
        ok "claude: present"
        return
    fi
    # The installer takes an optional version as its first argument.
    if fetch_run "https://claude.ai/install.sh" bash ${INIT_CLAUDE_VERSION:+"$INIT_CLAUDE_VERSION"}; then
        ok "claude: installed"
    else
        warn "claude: installation failed"
    fi
}

# link_into SRC DST: make SRC a symlink to DST. What is already in DST wins;
# a SRC that has to give way is kept as SRC.bak-<timestamp>.
link_into() {
    local src="$1" dst="$2"
    if [ -L "$src" ] && [ "$(readlink "$src")" = "$dst" ]; then
        ok "claude-link: $src already linked"
        return 0
    fi
    if [ -e "$src" ] || [ -L "$src" ]; then
        if pgrep -x claude >/dev/null 2>&1; then
            warn "claude-link: claude is running, $src not moved: close it and re-run"
            return 1
        fi
        if [ -e "$dst" ]; then
            run mv "$src" "${src}.bak-$(date +%Y%m%d%H%M%S)" || return 1
        else
            run mv "$src" "$dst" || return 1
        fi
    fi
    if [ ! -e "$dst" ] && ! is_dry; then
        info "claude-link: $dst does not exist yet, $src will be linked at a later start"
        return 0
    fi
    run ln -s "$dst" "$src" || return 1
    CHOWN_PATHS+=("$src")
    is_dry || ok "claude-link: $src -> $dst"
}

step_claude_link() {
    local persist="${INIT_CLAUDE_PERSIST_DIR:-}"
    if [ -z "$persist" ]; then
        skip "claude-link: INIT_CLAUDE_PERSIST_DIR is not set"
        return
    fi
    if [ ! -e "$persist" ] && [ ! -d "${HOME}/.claude" ]; then
        run mkdir -p "$persist"
        CHOWN_PATHS+=("$persist")
    elif [ ! -d "$(dirname "$persist")" ]; then
        run mkdir -p "$(dirname "$persist")"
    fi
    link_into "${HOME}/.claude" "$persist" || return
    link_into "${HOME}/.claude.json" "${persist}/claude.json"
}

step_config_repo() {
    local repo="${INIT_CONFIG_REPO:-}"
    local dir installer name
    if [ -z "$repo" ]; then
        skip "config-repo: INIT_CONFIG_REPO is not set"
        return
    fi
    # owner/name is short for a GitHub repository; URLs and local paths are used as given.
    case "$repo" in
        *://* | /* | ./* | git@*) ;;
        */*) repo="https://github.com/${repo}.git" ;;
    esac
    name="$(basename "$repo" .git)"
    dir="${INIT_CONFIG_DIR:-${HOME}/work/${name}}"
    installer="${INIT_CONFIG_INSTALL:-install.sh}"
    if [ ! -d "${dir}/.git" ]; then
        if [ -n "${GIT_PERSONAL_ACCESS_TOKEN:-}" ] && [ "${repo#https://}" != "$repo" ]; then
            # The token is read from the environment by the helper, for this one
            # command: it is not written to the clone's configuration.
            # shellcheck disable=SC2016
            as_user git -c credential.helper= \
                -c credential.helper='!f() { echo username=x-access-token; echo "password=${GIT_PERSONAL_ACCESS_TOKEN}"; }; f' \
                clone -q "$repo" "$dir"
        else
            as_user git clone -q "$repo" "$dir"
        fi || {
            warn "config-repo: clone failed (is a Git token with access to it injected?)"
            return
        }
    fi
    if is_dry; then
        echo "[init] DRY-RUN: run ${dir}/${installer} if it exists"
    elif [ ! -f "${dir}/${installer}" ]; then
        warn "config-repo: ${dir}/${installer} not found"
    elif as_user sh "${dir}/${installer}"; then
        ok "config-repo: ${installer} done"
    else
        warn "config-repo: ${dir}/${installer} exited with an error"
    fi
}

step_opencode() {
    local args=(--no-modify-path)
    if command -v opencode >/dev/null; then
        ok "opencode: present"
        return
    fi
    # PATH is set by env.sh (shell-env step), so the installer must not edit ~/.bashrc.
    [ -n "${INIT_OPENCODE_VERSION:-}" ] && args+=(--version "$INIT_OPENCODE_VERSION")
    if fetch_run "https://opencode.ai/v2/install" bash "${args[@]}"; then
        ok "opencode: installed"
    else
        warn "opencode: installation failed"
    fi
}

# OpenCode configuration for Albert API. The key is never written: the provider
# names the variable ("env") and OpenCode reads it at run time.
step_albert() {
    local dir="${HOME}/.config/opencode"
    local file="${dir}/opencode.json"
    local base="${INIT_ALBERT_BASE_URL:-https://albert.api.etalab.gouv.fr/v1}"
    local model="${INIT_ALBERT_MODEL:-deepseek-v4-flash}"
    local defaults tmp
    if [ -z "${ALBERT_API_KEY:-}" ]; then
        skip "albert: ALBERT_API_KEY is not set: add it to the service environment (a Vault secret), then re-run; OpenCode has no Albert provider"
        return
    fi
    if ! command -v jq >/dev/null; then
        warn "albert: jq not found, $file not written"
        return
    fi
    # shellcheck disable=SC2016  # jq variables, not shell ones
    defaults="$(jq -n --arg base "$base" --arg model "$model" '{
        "$schema": "https://opencode.ai/config.json",
        model: ("albert/" + $model),
        providers: {albert: {
            name: "Albert API",
            env: ["ALBERT_API_KEY"],
            package: "@opencode/ai/providers/openai-compatible",
            settings: {baseURL: $base},
            models: ({($model): {}} + {
                "deepseek-v4-flash": {name: "DeepSeek V4 Flash (Albert)", limit: {context: 131072, output: 32768}},
                "gpt-oss-120b": {name: "gpt-oss 120B (Albert)", limit: {context: 131072, output: 32768}}
            })
        }}
    }')" || {
        warn "albert: could not build the configuration"
        return
    }
    if is_dry; then
        echo "[init] DRY-RUN: fill absent keys of $file (mode 600) with the Albert provider, model albert/$model"
        [ -e "${file}c" ] && echo "[init] DRY-RUN: remove the default model of ${file}c"
        return
    fi
    mkdir -p "$dir"
    CHOWN_PATHS+=("${HOME}/.config" "$dir" "$file")
    [ -s "$file" ] || (umask 077 && echo "{}" >"$file")
    chmod 600 "$file"
    tmp="$(mktemp)" || {
        warn "albert: mktemp failed"
        return
    }
    # Existing values win, as for the code-server settings.
    if jq --argjson defaults "$defaults" '$defaults * .' "$file" >"$tmp" 2>/dev/null; then
        if cmp -s "$tmp" "$file"; then
            ok "albert: $file already up to date"
        else
            cat "$tmp" >"$file"
            ok "albert: provider written to $file"
        fi
    else
        warn "albert: $file is not plain JSON (comments?), left untouched"
    fi
    # The platform writes opencode.jsonc for its own models. OpenCode reads it after
    # opencode.json, so its default model would win: drop that key, keep the provider.
    if [ -s "${file}c" ]; then
        if ! jq 'if (.model // "" | startswith("albert/")) then . else del(.model) end' "${file}c" >"$tmp" 2>/dev/null; then
            warn "albert: ${file}c is not plain JSON, its default model may win over Albert"
        elif [ "$(jq -S . "${file}c")" != "$(jq -S . "$tmp")" ]; then
            cat "$tmp" >"${file}c"
            ok "albert: default model of ${file}c removed, Albert is the default"
        fi
    fi
    rm -f "$tmp"
}

# Nothing to write: the platform puts its provider in opencode.jsonc before this script.
step_datalab() {
    local file="${HOME}/.config/opencode/opencode.jsonc"
    if [ -s "$file" ]; then
        ok "datalab: OpenCode is configured by the platform"
    else
        warn "datalab: $file not found: enable 'AI Assistant' in the service configuration"
    fi
}

step_albert_vscode() {
    local ext="${INIT_ALBERT_VSCODE_EXTENSION:-sst-dev.opencode}"
    if [ "${INIT_ALBERT_VSCODE:-0}" != 1 ]; then
        skip "albert-vscode: INIT_ALBERT_VSCODE is not 1"
        return
    fi
    if ! command -v code-server >/dev/null; then
        skip "albert-vscode: code-server not found"
        return
    fi
    if grep -qixF -- "$ext" <<<"$(code-server --list-extensions 2>/dev/null </dev/null || true)"; then
        ok "albert-vscode: $ext present"
    elif as_user code-server --install-extension "$ext"; then
        is_dry || ok "albert-vscode: $ext installed"
    else
        warn "albert-vscode: could not install $ext"
    fi
}

step_uv_sync() {
    local dirs="${INIT_UV_SYNC_DIRS:-}"
    local dir
    if [ -z "$dirs" ]; then
        skip "uv-sync: INIT_UV_SYNC_DIRS is not set"
        return
    fi
    local IFS=:
    for dir in $dirs; do
        if [ ! -f "${dir}/pyproject.toml" ]; then
            warn "uv-sync: no pyproject.toml in $dir"
        elif as_user uv sync --locked --directory "$dir"; then
            is_dry || ok "uv-sync: $dir"
        else
            warn "uv sync failed in $dir"
        fi
    done
}

step_ownership() {
    local path group existing=()
    if [ -z "$TARGET_USER" ]; then
        skip "ownership: not running as root"
        return
    fi
    group="${GROUPNAME:-users}"
    for path in "${CHOWN_PATHS[@]}"; do
        [ -e "$path" ] || [ -L "$path" ] || is_dry || continue
        existing+=("$path")
    done
    [ "${#existing[@]}" -eq 0 ] && return
    run chown -h "${TARGET_USER}:${group}" "${existing[@]}" && ok "ownership"
}

# ---------------------------------------------------------------------------

main() {
    local step target_home
    while [ $# -gt 0 ]; do
        case "$1" in
            --dry-run) DRY_RUN=1 ;;
            --strict) STRICT=1 ;;
            --only)
                ONLY="${2:?--only needs a value}"
                shift
                ;;
            --only=*) ONLY="${1#*=}" ;;
            --skip)
                SKIP="${2:?--skip needs a value}"
                shift
                ;;
            --skip=*) SKIP="${1#*=}" ;;
            -h | --help)
                usage
                exit 0
                ;;
            INIT_*=*)
                if [[ "$1" =~ ^INIT_[A-Z0-9_]+= ]]; then
                    export "${1?}"
                    [ "${1%%=*}" = INIT_DRY_RUN ] && DRY_RUN="${1#*=}"
                    [ "${1%%=*}" = INIT_SKIP ] && SKIP="${1#*=}"
                else
                    echo "init.sh: invalid variable name in '${1%%=*}'" >&2
                    exit 2
                fi
                ;;
            *)
                echo "init.sh: unknown argument '$1' (see --help)" >&2
                exit 2
                ;;
        esac
        shift
    done
    check_step_names "$ONLY"
    check_step_names "$SKIP"
    PROFILE="${INIT_PROFILE:-claude}"
    PROFILE_STEPS="$(profile_steps "$PROFILE")" || {
        echo "init.sh: unknown profile '$PROFILE' (profiles: none claude albert datalab)" >&2
        exit 2
    }

    # As root, files must land in the service user's home and belong to that user.
    if is_root; then
        target_home="$(getent passwd "${USERNAME:-onyxia}" | cut -d: -f6)"
        if [ -z "$target_home" ]; then
            warn "running as root and user '${USERNAME:-onyxia}' does not exist: set USERNAME"
        else
            TARGET_USER="${USERNAME:-onyxia}"
            if [ "$target_home" != "$HOME" ]; then
                info "running as root: HOME set to $target_home instead of $HOME"
                export HOME="$target_home"
            fi
        fi
    fi
    export PATH="${HOME}/.local/bin:${HOME}/.opencode/bin:${PATH}"
    is_dry && info "dry run: nothing is changed"
    info "profile $PROFILE: $PROFILE_STEPS"

    for step in $STEPS; do
        want "$step" || continue
        case "$step" in
            settings) step_settings ;;
            extensions) step_extensions ;;
            uv) step_uv ;;
            git) step_git ;;
            gh) step_gh ;;
            shell-env) step_shell_env ;;
            claude) step_claude ;;
            claude-link) step_claude_link ;;
            config-repo) step_config_repo ;;
            opencode) step_opencode ;;
            albert) step_albert ;;
            albert-vscode) step_albert_vscode ;;
            datalab) step_datalab ;;
            uv-sync) step_uv_sync ;;
            ownership) step_ownership ;;
        esac
    done

    info "done, ${WARNINGS} warning(s)"
    if [ "$STRICT" = 1 ] && [ "$WARNINGS" -gt 0 ]; then
        exit 1
    fi
    exit 0
}

# Everything above is parsed before anything runs: a truncated download fails
# here instead of running half a script.
main "$@"
