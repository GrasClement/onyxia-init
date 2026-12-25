# Changelog

Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Fixed

- `gh` works without a login when Onyxia provides the Git token as a connected Git profile
  (`~/.git-credentials`) instead of `GIT_PERSONAL_ACCESS_TOKEN`.
- S3 keys renewed in `~/.aws/credentials` win over the expired ones of the pod, and
  `doctor.sh` and `restore-data.sh` accept them.
- `albert` profile: Albert is OpenCode's default model even when the platform wrote its own
  `opencode.jsonc`.

### Changed

- The documentation follows Diátaxis: the README is an overview, its content moved to
  `docs/how-to/` and `docs/reference/`, with a map in `docs/README.md`.
- The documentation, ROADMAP and ADR 0003 record the fresh-pod run of `main` (2026-12-25) and what the
  platform now provides itself: OpenCode, its extension and their configuration.
- **Breaking:** `init.sh` no longer names a configuration repository. Set
  `INIT_CONFIG_REPO` (and optionally `INIT_CONFIG_DIR`, `INIT_CONFIG_INSTALL`) in the
  service's init arguments or environment, otherwise the step is skipped.
- **Breaking:** `uv sync` runs only in the directories listed in `INIT_UV_SYNC_DIRS`,
  with `--locked`, and reports failures. It used to run in every project of `~/work`.
- Settings defaults fill absent keys only; existing values, nested ones included, are kept.
- `GH_TOKEN` and `PATH` come from `~/.config/onyxia-init/env.sh`, sourced at the top of
  `~/.bashrc`; a stored `gh auth login` wins over the injected token.
- uv is installed with its official installer instead of pip; the uv and Claude Code
  installers are downloaded to a file before running and accept a pinned version.
- Messages, comments and README are in English.

### Added

- `datalab` profile: OpenCode with the models of the platform, no key to provide.
- Tutorial `docs/tutorials/first-service.md`.
- MIT licence, `CONTRIBUTING.md`.
- Profiles: `INIT_PROFILE=none|claude|albert` (default `claude`, the former behaviour)
  chooses the steps. `none` installs the development tools only; `albert` installs
  OpenCode and declares Albert API as its provider, reading `ALBERT_API_KEY` from the
  environment. ADR 0003.
- Steps `opencode`, `albert` and `albert-vscode` (OpenCode extension, opt-in with
  `INIT_ALBERT_VSCODE=1`); `env.sh` puts `~/.opencode/bin` on the `PATH` when it exists.
- The Claude Code extension is in the default extension list of the `claude` profile only.
- `--dry-run`, `--strict`, `--only`, `--skip`, `--help` and `INIT_NAME=VALUE` arguments.
- `claude-link` step: links `~/.claude` and `~/.claude.json` into `INIT_CLAUDE_PERSIST_DIR`.
- Warning count in the last line; exit 1 with `--strict`.
- Test suite with stubs (`tests/`), public-repository guard, CI workflow.
- `AGENTS.md`, `ROADMAP.md`, ADR 0001.
- `ROADMAP.md` is the handoff: owner actions, decisions with options and a
  recommendation, next tasks with done criteria, how to resume from a fresh clone.

- `doctor.sh`: read-only check of a pod, exit status is the number of failed checks.
- `restore-data.sh`: S3 restore with the aws CLI, dry run by default, never deletes,
  prints object count and size on both sides.
- `register-mcp.sh`: idempotent MCP server registration.
- `install-grobid.sh`: GROBID 0.9.1 with a JDK 21 under an explicit prefix, including
  the executable bits of `pdfalto` and the native libraries. ADR 0002.

### Fixed

- The whole home directory, persistent volume included, is no longer `chown -R`-ed at
  each start: as root, only the files written by the script change owner.
- The script is parsed completely before it runs and child commands no longer read its
  stdin, so a truncated download or a prompting command cannot derail it.
- A failed `gh` installation no longer breaks every new shell (guarded completion line).
- A settings file with comments is left untouched, without a leftover temporary file.
- Distinct messages for a failed clone, a missing installer and a failing installer.

### Removed

- Hardcoded account and repository names.
