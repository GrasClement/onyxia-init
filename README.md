# onyxia-init

Init script for Onyxia VSCode (code-server) services: it makes a fresh pod usable again
after each start. One self-contained file, safe to re-run, no secret and no personal
name inside: everything specific comes from the environment or from arguments.

## Use

In Onyxia, *My account > Service configuration > Init script*, give the raw URL of
`init.sh` on `main`:

```
https://raw.githubusercontent.com/<owner>/onyxia-init/main/init.sh
```

and, in the arguments field, the variables you need as `INIT_NAME=VALUE` words
(no spaces in values). A variable exported in the pod environment works too.

### First start of a new service

A service has its own work volume: a new service starts with an empty one. The init script
then redoes everything that can be automated; three things stay manual.

| Automatic at each start | By hand, once per new service |
|---|---|
| extensions, `gh`, Claude Code, the configuration repository and its installer (needs `INIT_CONFIG_REPO`), `uv sync` (needs `INIT_UV_SYNC_DIRS`) | `claude` login in the browser |
| `gh` authentication, from the Git profile connected in the Onyxia account | each project's `.env`, from its `.env.example` |
| S3 keys, valid 7 days (injected by Onyxia, not by this script) | `uv sync` with the extras a project needs |

With no init argument, the configuration repository and `uv sync` are skipped.

To renew expired S3 keys without a new service: paste the `~/.aws/credentials` script shown by
Onyxia in a terminal, then open a new terminal, where `env.sh` drops the expired variables.
Processes already running (notebooks, Claude Code) keep the old keys until restarted.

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

Below, *init URL* and *init arguments* are the two init fields of the service
configuration, and a *Vault secret* is a secret created under *My secrets* and named in
the service's Vault field, whose keys the service exports as environment variables (lu,
image start script; the Albert case is non vérifié). While a branch is under test, put
the branch name in place of `main` in the URL.

### `none`: development tools only

No AI tool and no AI configuration: no Claude Code, no `~/.claude` link, no
configuration repository, no OpenCode, and the Claude Code extension is left out of the
default extension list.

| Setting | Value |
|---|---|
| init URL | `https://raw.githubusercontent.com/<owner>/onyxia-init/main/init.sh` |
| init arguments | `INIT_PROFILE=none` (plus `INIT_UV_SYNC_DIRS=/path/a:/path/b` if wanted) |
| Vault secret | none needed |

### `claude`: Claude Code and a configuration repository

| Setting | Value |
|---|---|
| init URL | `https://raw.githubusercontent.com/<owner>/onyxia-init/main/init.sh` |
| init arguments | `INIT_PROFILE=claude` (or nothing: it is the default) |
| Vault secret | `INIT_CONFIG_REPO=owner/name`, `INIT_UV_SYNC_DIRS=/path/a:/path/b`, and `INIT_CLAUDE_PERSIST_DIR=/path` unless the configuration repository's installer makes the `~/.claude` links itself |
| Git token | saved in the Onyxia account, with read access to the configuration repository |

### `albert`: Albert API through OpenCode

[Albert API](https://ia.numerique.gouv.fr/outils-ia/albert-api/) is the generative AI
API of the French State, operated by the DINUM, with an OpenAI-compatible interface.
The profile installs [OpenCode](https://opencode.ai) (a terminal coding agent) and
declares Albert as its provider in `~/.config/opencode/opencode.json` (mode 600). That
file names the variable, not the key: OpenCode reads `ALBERT_API_KEY` from the
environment of the terminal it runs in. Without the variable the `albert` step prints
`SKIP` and writes nothing; OpenCode is still installed.

| Setting | Value |
|---|---|
| init URL | `https://raw.githubusercontent.com/<owner>/onyxia-init/main/init.sh` |
| init arguments | `INIT_PROFILE=albert` (plus `INIT_ALBERT_VSCODE=1` for the VS Code extension) |
| Vault secret | `ALBERT_API_KEY=<your key>`, a key created on the Albert playground |

Optional variables: `INIT_ALBERT_MODEL` (default `deepseek-v4-flash`; `gpt-oss-120b`
is also declared), `INIT_ALBERT_BASE_URL` (default
`https://albert.api.etalab.gouv.fr/v1`), `INIT_OPENCODE_VERSION`,
`INIT_ALBERT_VSCODE_EXTENSION` (default `sst-dev.opencode`, from Open VSX).

Then, in a terminal of the pod: `opencode`. Keys already in `opencode.json` win over
the defaults, as for the code-server settings, so an edited model survives a re-run;
delete the file to start again from the defaults.

## What it does at each start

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

## Optional tools

Run by hand from a clone; none is part of the start path. Each has `--help`.

| Script | Purpose |
|---|---|
| `doctor.sh` | Read-only check of a pod: tools, gh login, `~/.claude` links, MCP server, GROBID, S3 credentials. Exit status is the number of failed checks. |
| `restore-data.sh` | Copies an S3 prefix into a directory with the aws CLI and the `AWS_*` variables of the pod. |
| `register-mcp.sh` | Registers an MCP server in Claude Code unless the name already exists. |
| `install-grobid.sh` | Installs GROBID 0.9.1 and a JDK 21 under a prefix; starts it in the foreground. |

```
bash doctor.sh --mcp <name> --grobid http://localhost:8070 --s3 "$RESTORE_S3_URI"

bash restore-data.sh "$RESTORE_S3_URI" "$RESTORE_DEST"            # dry run: lists, copies nothing
bash restore-data.sh --apply "$RESTORE_S3_URI" "$RESTORE_DEST"    # copies, then compares counts

bash register-mcp.sh <name> -- uv run --directory "$PROJECT_DIR" --env-file "$ENV_FILE" <entry-point>

GROBID_PREFIX="$HOME/work/.opt" bash install-grobid.sh install
GROBID_PREFIX="$HOME/work/.opt" bash install-grobid.sh start
```

- **Restore.** Never deletes. Refuses a non-empty destination unless `--force`. Prints
  object count and bytes of the source, then of the destination: keep them as the
  reference. Exit 4 means the credentials were refused: the ones a pod receives expire
  (about a week, lu), so restore early in the life of a pod or export fresh ones.
- **GROBID.** `GROBID_PREFIX` is required on purpose: under the work volume it survives
  the pod (about 2 GB plus about 1.5 GB of build cache), elsewhere it is rebuilt each
  time. `install` also makes `pdfalto` and the native libraries executable.
  The first `start` compiles and needs the network.
- **MCP.** The command after `--` is stored as given; the env file it names is not read.

## Test

```
bash tests/run.sh                                        # stubs, throwaway HOME
uvx --from shellcheck-py shellcheck -x ./*.sh tests/*.sh
bash tests/check-public.sh                               # no secret, no personal name
bash init.sh --dry-run                                   # on a pod: prints, changes nothing
```

CI runs the first three on each pull request. Pods execute `main` directly: merge through
a pull request with green CI.

## Status of the facts this relies on

| Fact | Status |
|---|---|
| The service runs `curl <script> \| bash -s -- <args>` after exporting Vault secrets as variables | lu (image start script, 2026-12-22) |
| The VSCode image runs as a non-root user with passwordless sudo | vérifié 2026-12-22 on a running pod |
| `init.sh --dry-run` on a running pod changes nothing; the test suite passes | vérifié 2026-12-22 |
| A complete run at the start of a fresh pod (`claude` profile, `INIT_CONFIG_REPO` set): 0 warnings, `~/.claude` linked | vérifié 2026-12-25 |
| `gh` works without login through `GH_TOKEN` on a fresh pod | vérifié 2026-12-25 (connected Git profile) |
| `GIT_PERSONAL_ACCESS_TOKEN` can be empty, the token of a connected Git profile being stored in `~/.git-credentials` | vérifié 2026-12-25 on a running pod |
| Expired `AWS_*` variables win over `~/.aws/credentials`, even with `AWS_PROFILE` set; unsetting them is enough (aws-cli 2.43.7) | vérifié 2026-12-25 |
| Running as root (`runuser`, narrow `chown`) | non vérifié (stubs only) |
| Version pinning of the uv and Claude Code installers | lu |
| `doctor.sh` on a running pod (GROBID alive, MCP server found, expired keys reported) | vérifié 2026-12-22 |
| `restore-data.sh`: dry run on eight prefixes, then `--apply` of a 14-object prefix with matching counts, against the platform store with a valid session token (aws-cli 2.43.7) | vérifié 2026-12-23 |
| `restore-data.sh` exits 4 with the store's `InvalidAccessKeyId` on expired pod keys | vérifié 2026-12-22 |
| Listing all buckets times out (30 s) with valid keys, listing a prefix answers in 2 s | vérifié 2026-12-23, once |
| `aws s3 sync --dryrun` creates the empty destination directory | vérifié 2026-12-23 |
| `install-grobid.sh install` into a scratch prefix: Temurin 21.0.13 from the Adoptium API, 0.9.1 tag archive (401 MB, sha256 `640b3361…86ec9`), 346 MB + 1.7 GB on disk | vérifié 2026-12-22 |
| After `unzip` of that archive only `lib/lin-64/libwapiti.so` lacks the executable bit; `pdfalto` has it | vérifié 2026-12-22 |
| GROBID fails without the mode fix (it may depend on the extraction tool) | lu |
| `install-grobid.sh start`: same command as an instance seen running 0.9.1 on Temurin 21, not started through this script | non vérifié |
| `register-mcp.sh`: `claude mcp get` exits 1 for an unknown name, 0 for a known one (2.1.354) | vérifié 2026-12-22 |
| `register-mcp.sh` adding a server for real, then finding it on a second run (2.1.358, disposable `HOME`, placeholder command) | vérifié 2026-12-25 |
| Albert API base URL `https://albert.api.etalab.gouv.fr/v1`, OpenAI-compatible `POST /v1/chat/completions` | lu (Albert guide "Coder avec Albert API", its OpenAPI 0.9.8, and the two community setups cited in ADR 0003), 2026-12-23 |
| `GET /health` answers `{"status":"ok"}`; `GET /v1/models` without a key answers 401 | vérifié 2026-12-23 |
| A call with a key (`GET /v1/models`, a chat completion) | non vérifié: no key was available |
| Model ids `deepseek-v4-flash` (code, 131072 tokens, access being restricted to partner administrations) and `gpt-oss-120b` (general, tool calling, 131072 tokens); `openweight-*` aliases may move | lu (Albert guide "Modèles disponibles"), 2026-12-23 |
| Albert does not serve `/v1/messages` (Anthropic format) nor `/v1/responses`: Claude Code and Codex CLI cannot use it directly | lu (Albert guide), 2026-12-23 |
| OpenCode installer `https://opencode.ai/v2/install`: installs into `~/.opencode/bin`, accepts `--version` and `--no-modify-path` | lu (installer source), 2026-12-23 |
| OpenCode reads `~/.config/opencode/opencode.json`; a provider with `package: @opencode/ai/providers/openai-compatible`, `settings.baseURL` and `env: [VAR]` takes its key from `VAR` | lu (OpenCode docs and the Albert guide's OpenCode V2 example), 2026-12-23 |
| OpenCode talking to Albert from a pod | non vérifié |
| Terminals opened in code-server see the Vault-exported `ALBERT_API_KEY` | non vérifié |
| `sst-dev.opencode` on Open VSX (1.0.1, updated 2026-12-02) and working in code-server | lu for the listing (Open VSX API, 2026-12-23); working: non vérifié |

See `CHANGELOG.md`, `ROADMAP.md` and `docs/adr/`.
