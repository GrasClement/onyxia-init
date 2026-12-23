# 0003. Setup profiles, and OpenCode for Albert API

Status: Proposed (2026-12-23). Waiting for the owner's three fresh-pod runs (ROADMAP).

## Context

`init.sh` installed Claude Code and its configuration for every service. The owner wants
three kinds of pods: one with no AI tool, one with Claude Code and the private
configuration repository (the existing behaviour), and one using Albert API, the State's
generative AI API, which is OpenAI-compatible. Albert does not serve the Anthropic
`/v1/messages` format (lu, Albert guide), so Claude Code cannot use it directly. Two
community setups were read: one installs the Pi agent on the same platform and writes
the key to a file read by `~/.bashrc`; the other is a VS Code extension that plugs Albert
into GitHub Copilot Chat. The Albert guide "Coder avec Albert API" gives configurations
for OpenCode, Pi, Cline and Kilo Code.

## Decision

- One variable, `INIT_PROFILE`, names a profile; a profile is a list of steps taken
  from `STEPS`, kept in `STEPS` order. `--only` and `--skip` keep their meaning inside
  that list. The default is `claude`, so a service that sets nothing behaves as before.
- Steps shared by all profiles stay as they are; the AI steps belong to one profile each.
  The configuration repository belongs to `claude`: `none` means no AI configuration.
- For Albert: OpenCode, installed with its official installer like uv and Claude Code
  (pinnable, `--no-modify-path` because `env.sh` owns the `PATH`).
- The provider block names the variable (`env: ["ALBERT_API_KEY"]`) instead of holding
  the key. The key only exists in the environment set by the service; the file is still
  written with mode 600 and only its absent keys are filled, so user edits survive.
- Without `ALBERT_API_KEY` the `albert` step is skipped with a message; OpenCode is
  still installed so that the key can be added later.
- The VS Code side is an opt-in step (`INIT_ALBERT_VSCODE=1`) that installs the
  OpenCode extension from Open VSX; it reuses the same configuration.

## Alternatives rejected

- **Profiles as separate scripts.** Breaks ADR 0001 (one fetched file) and duplicates the
  shared steps.
- **A profile only switching variables on** (e.g. setting `INIT_CLAUDE_PERSIST_DIR`).
  The steps that need no variable (Claude Code install) would still run in `none`.
- **Pi instead of OpenCode.** Needs Node through nvm; OpenCode is one binary, has an
  official installer and an editor extension, and is the first tool of the Albert guide.
- **Cline or Kilo Code.** Their configuration in the guide holds the key in clear (Cline)
  or is an editor-first tool; OpenCode works both in the terminal and in the editor.
- **The Copilot Chat gateway extension.** Needs GitHub Copilot signed in and VS Code
  1.125 or later; code-server uses Open VSX, where Copilot is not published.
- **Writing the key to a file** (as the Pi setup does) and exporting it from `~/.bashrc`.
  The key would sit on disk; the env reference gives the same result without it.
- **Validating the key at start** (`GET /v1/models`). A network call with a secret on
  every start; better as a `doctor.sh` check later.

## Consequences

- The owner sets `INIT_PROFILE` per service; nothing changes for services that do not.
- A terminal that does not see `ALBERT_API_KEY` gets a 401 from Albert (non vérifié that
  code-server terminals inherit the Vault variables).
- Model ids move with Albert's catalogue; `deepseek-v4-flash` access is being restricted
  to partner administrations (lu), so `INIT_ALBERT_MODEL` may have to change.
