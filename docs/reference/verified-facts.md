# Facts this repository relies on

Status: **verified** (tested, with the date), **read** (read in code or docs, not run),
**not verified**.

| Fact | Status |
|---|---|
| The service runs `curl <script> \| bash -s -- <args>` after exporting Vault secrets as variables | verified 2026-12-25 (pod start log and image start script) |
| With sudo available, the image writes the Vault secrets in clear to `/etc/environment` | verified 2026-12-25 |
| The VSCode image runs as a non-root user with passwordless sudo | verified 2026-12-22 on a running pod |
| `init.sh --dry-run` on a running pod changes nothing; the test suite passes | verified 2026-12-22 |
| A complete run of `main` at the start of a fresh pod (`claude` profile, `INIT_CONFIG_REPO` set): 0 warnings, `~/.claude` linked by the configuration repository's installer, `doctor.sh` 0 failed checks | verified 2026-12-25 |
| A private `INIT_CONFIG_REPO` is cloned without `GIT_PERSONAL_ACCESS_TOKEN`, with the connected Git profile | verified 2026-12-25 |
| `claude-link` with `INIT_CLAUDE_PERSIST_DIR`, and `uv-sync` with `INIT_UV_SYNC_DIRS`, at the start of a pod | not verified (both variables were unset) |
| `gh` works without login through `GH_TOKEN` on a fresh pod | verified 2026-12-25 (connected Git profile) |
| `GIT_PERSONAL_ACCESS_TOKEN` can be empty, the token of a connected Git profile being stored in `~/.git-credentials` | verified 2026-12-25 on a running pod |
| Expired `AWS_*` variables win over `~/.aws/credentials`, even with `AWS_PROFILE` set; unsetting them is enough (aws-cli 2.43.7) | verified 2026-12-25 |
| `doctor.sh` and `restore-data.sh` accept keys present only in `~/.aws/credentials` | not verified on the platform store (stubs only) |
| Running as root (`runuser`, narrow `chown`) | not verified (stubs only) |
| Version pinning of the uv and Claude Code installers | read |
| `doctor.sh` on a running pod (GROBID alive, MCP server found, expired keys reported) | verified 2026-12-22 |
| `restore-data.sh`: dry run on eight prefixes, then `--apply` of a 14-object prefix with matching counts, against the platform store with a valid session token (aws-cli 2.43.7) | verified 2026-12-23 |
| `restore-data.sh` exits 4 with the store's `InvalidAccessKeyId` on expired pod keys | verified 2026-12-22 |
| Listing all buckets times out (30 s) with valid keys, listing a prefix answers in 2 s | verified 2026-12-23, once |
| `aws s3 sync --dryrun` creates the empty destination directory | verified 2026-12-23 |
| `install-grobid.sh install` into a scratch prefix: Temurin 21.0.13 from the Adoptium API, 0.9.1 tag archive (401 MB, sha256 `640b3361…86ec9`), 346 MB + 1.7 GB on disk | verified 2026-12-22 |
| After `unzip` of that archive only `lib/lin-64/libwapiti.so` lacks the executable bit; `pdfalto` has it | verified 2026-12-22 |
| GROBID fails without the mode fix (it may depend on the extraction tool) | read |
| `install-grobid.sh start`: same command as an instance seen running 0.9.1 on Temurin 21, not started through this script | not verified |
| `register-mcp.sh`: `claude mcp get` exits 1 for an unknown name, 0 for a known one (2.1.354) | verified 2026-12-22 |
| `register-mcp.sh` adding a server for real, then finding it on a second run (2.1.358, disposable `HOME`, placeholder command) | verified 2026-12-25 |
| Albert API base URL `https://albert.api.etalab.gouv.fr/v1`, OpenAI-compatible `POST /v1/chat/completions` | read (Albert guide "Coder avec Albert API", its OpenAPI 0.9.8, and the two community setups cited in ADR 0003), 2026-12-23 |
| `GET /health` answers `{"status":"ok"}`; `GET /v1/models` without a key answers 401 | verified 2026-12-23 |
| A call with a key (`GET /v1/models`, a chat completion) | verified 2026-12-25: both default model ids answer; an invalid key gets 401 `Invalid API key` |
| Model ids `deepseek-v4-flash` (code, 131072 tokens, access being restricted to partner administrations) and `gpt-oss-120b` (general, tool calling, 131072 tokens); `openweight-*` aliases may move | read (Albert guide "Modèles disponibles"), 2026-12-23 |
| Albert does not serve `/v1/messages` (Anthropic format) nor `/v1/responses`: Claude Code and Codex CLI cannot use it directly | read (Albert guide), 2026-12-23 |
| OpenCode installer `https://opencode.ai/v2/install`: installs into `~/.opencode/bin`, accepts `--version` and `--no-modify-path` | read (installer source), 2026-12-23 |
| OpenCode reads `~/.config/opencode/opencode.json`; a provider with `package: @opencode/ai/providers/openai-compatible`, `settings.baseURL` and `env: [VAR]` takes its key from `VAR` | read (OpenCode docs and the Albert guide's OpenCode V2 example), 2026-12-23 |
| The image ships OpenCode 2.5.1 in `/usr/local/bin`, and the pod starts with an `~/.config/opencode/opencode.jsonc` for the platform's LLM service | verified 2026-12-25 |
| The platform writes that file, writable, before the init script when *AI Assistant* is enabled | read (public chart), 2026-12-25 |
| With both files, the default model of `opencode.jsonc` wins; once the `albert` step has removed it, OpenCode 2.5.1 sends prompts and `ALBERT_API_KEY` to the Albert provider without `-m` | verified 2026-12-25 (disposable `HOME`, local stub server) |
| OpenCode gets an answer from the platform's model with the platform's own configuration | verified 2026-12-25 |
| `none`, `albert` and `datalab` at the start of a fresh pod | not verified |
| *My account > AI* accepts providers added by the user, but the browser lists their models itself (read, Onyxia documentation). Albert answers 405 to the browser's preflight request and sends no `Access-Control-Allow-Origin`, so it cannot be added there | verified 2026-12-25 for the answers of Albert |
| OpenCode 2.5.1 gets an answer from Albert (`deepseek-v4-flash`) after `init.sh INIT_PROFILE=albert --only albert` | verified 2026-12-25 on a running pod (disposable `HOME`), not at the start of a fresh one |
| Terminals opened in code-server see the Vault-exported `ALBERT_API_KEY` | verified 2026-12-25 |
| `sst-dev.opencode` 1.0.1 is preinstalled by the image | verified 2026-12-25; working in code-server: not verified |
