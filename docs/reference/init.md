# `init.sh`: profiles, steps and variables

## Profiles

`INIT_PROFILE` chooses which steps run. The default is `claude`, the behaviour before
profiles existed, so a service that sets nothing keeps working as before. `--only` and
`--skip` then narrow the profile's list; a step named in `--only` that is outside the
profile is reported as `SKIP`. The first lines of every run print the profile and its steps.

| Profile | Steps |
|---|---|
| `none` | settings extensions uv git gh shell-env uv-sync ownership |
| `claude` (default) | settings extensions uv git gh shell-env claude claude-link config-repo uv-sync ownership |
| `albert` | settings extensions uv git gh shell-env opencode albert albert-vscode uv-sync ownership |
| `datalab` | settings extensions uv git gh shell-env opencode datalab uv-sync ownership |

## Steps

| Step | Action | Variables |
|---|---|---|
| `settings` | code-server user settings: defaults fill absent keys, existing values win | |
| `extensions` | installs missing code-server extensions | `INIT_EXTENSIONS` |
| `uv` | installs uv when missing (official installer) | `INIT_UV_VERSION` |
| `git` | `git config --global push.autoSetupRemote true` | |
| `gh` | installs `gh` when missing (`apt-get update` and `install`, with sudo) | |
| `shell-env` | writes `~/.config/onyxia-init/env.sh` and sources it from `~/.bashrc` | |
| `claude` | installs Claude Code when missing (official installer) | `INIT_CLAUDE_VERSION` |
| `claude-link` | links `~/.claude` and `~/.claude.json` into a directory that survives the pod | `INIT_CLAUDE_PERSIST_DIR` |
| `config-repo` | clones a configuration repository once, runs its installer | `INIT_CONFIG_REPO`, `INIT_CONFIG_DIR`, `INIT_CONFIG_INSTALL` |
| `opencode` | installs OpenCode when missing (official installer, `--no-modify-path`) | `INIT_OPENCODE_VERSION` |
| `albert` | Albert provider in `~/.config/opencode/opencode.json`, absent keys only | `ALBERT_API_KEY` (presence only), `INIT_ALBERT_MODEL`, `INIT_ALBERT_BASE_URL` |
| `albert-vscode` | installs the OpenCode extension in code-server | `INIT_ALBERT_VSCODE=1`, `INIT_ALBERT_VSCODE_EXTENSION` |
| `datalab` | checks that the platform configured OpenCode, writes nothing | |
| `uv-sync` | `uv sync --locked` in the listed projects only | `INIT_UV_SYNC_DIRS` (colon-separated) |
| `ownership` | as root only: `chown` of the files written by this script | `USERNAME`, `GROUPNAME` |

Which steps run depends on the profile (above). Steps whose variable is unset are skipped. Failures are printed as `WARN` and counted;
the script still exits 0 unless `--strict` is given. `bash init.sh --help` lists the flags
(`--dry-run`, `--strict`, `--only`, `--skip`).

Details worth knowing:

- **gh authentication.** `env.sh` exports `GH_TOKEN` from `GIT_PERSONAL_ACCESS_TOKEN`, else
  from the github.com entry that Onyxia stores in `~/.git-credentials` for a connected Git
  profile, only when `GH_TOKEN` is unset and no `gh auth login` is stored: a stored login
  wins. This script never writes the token to disk.
- **Renewed S3 keys.** When `~/.aws/credentials` holds keys, `env.sh` unsets the `AWS_*` keys
  the pod was started with: they would win over that file, even once expired.
  `~/.bashrc` is read by interactive terminals only; a script that needs these variables
  sources `env.sh` itself or is started with `BASH_ENV` pointing at it.
- **claude-link.** `~/.claude` becomes a link to `INIT_CLAUDE_PERSIST_DIR` and
  `~/.claude.json` a link to `claude.json` inside it. What is already in the persistent
  directory wins; a local copy that gives way is kept as `*.bak-<timestamp>`. Nothing is
  moved while a `claude` process runs. Leave the variable unset if the installer of your
  configuration repository already makes these links.
- **config-repo.** `INIT_CONFIG_REPO` is `owner/name` (GitHub), a URL or a local path.
  The default directory is `~/work/<name>`, the default installer `install.sh`.
- **Installers.** uv and Claude Code are downloaded to a temporary file and then run.
  A version can be pinned; no checksum is verified.
