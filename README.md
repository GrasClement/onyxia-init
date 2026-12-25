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
| `uv-sync` | `uv sync --locked` in the listed projects only | `INIT_UV_SYNC_DIRS` (colon-separated) |
| `ownership` | as root only: `chown` of the files written by this script | `USERNAME`, `GROUPNAME` |

Steps whose variable is unset are skipped. Failures are printed as `WARN` and counted;
the script still exits 0 unless `--strict` is given. `bash init.sh --help` lists the flags
(`--dry-run`, `--strict`, `--only`, `--skip`).

Details worth knowing:

- **gh authentication.** `env.sh` exports `GH_TOKEN` from `GIT_PERSONAL_ACCESS_TOKEN`
  (the Git token saved in the Onyxia account) only when `GH_TOKEN` is unset and no
  `gh auth login` is stored: a stored login wins. The token value is never written to disk.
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
| A complete run of this version at the start of a fresh pod | non vérifié |
| `gh` works without login through `GH_TOKEN` on a fresh pod | non vérifié |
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
| `register-mcp.sh` adding a server for real | non vérifié (stubs only) |

See `CHANGELOG.md`, `ROADMAP.md` and `docs/adr/`.
