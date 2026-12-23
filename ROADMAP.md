# Roadmap

Goal: a fresh pod becomes a working environment without manual steps, from this
repository plus variables that only the owner knows.

This file is the handoff: it is enough to resume from a fresh clone. Read `AGENTS.md`
first (the repository is public), then `CHANGELOG.md` and `docs/adr/`.

## State (2026-12-23)

- Pods execute `main`. Until pull requests #2 and #3 are merged, `main` is still the
  former two-file tree; everything described below lives on the stack
  `feature/harden-init` (#2) then `feature/pod-tools` (#3). Both are reviewed and green.
  Profiles (`INIT_PROFILE`, ADR 0003) are a third pull request stacked on #3, from
  `feature/ai-profiles`.
- Nothing has run on a fresh pod: see the status table in the README for what is
  **vérifié**, **lu** and **non vérifié**.

## Phase 1: safe, parametrised start script (done, 2026-12-22)

Success criterion: no identifier in the tree (`tests/check-public.sh`), shellcheck clean,
`tests/run.sh` green, `init.sh --dry-run` changes nothing on a live pod.

## Phase 2: optional tools (done, 2026-12-23)

Standalone scripts, run by hand from a clone: `doctor.sh` (read-only checks),
`restore-data.sh` (S3 restore), `install-grobid.sh`, `register-mcp.sh`.

Success criterion: each has a dry run, stub tests, and a README section; `doctor.sh`
runs on a live pod.

## Phase 3: fresh-pod acceptance (needs the owner)

Start a second service whose init script URL points at the branch under test, with the
`INIT_*` variables set, then run `doctor.sh`.

Success criterion: the "non vérifié" rows of the README status table become
"vérifié" with a date, or an issue is opened for each one that fails.

## Phase 4: setup profiles (code done 2026-12-23, needs the owner)

`INIT_PROFILE=none|claude|albert`, see the README and ADR 0003. For each run, start a
new service whose init URL points at `feature/ai-profiles`, then read the first lines
of the init log (`[init] profile ...`) and the warning count.

- [ ] **none**: init arguments `INIT_PROFILE=none`. Expect: uv, gh and git set up;
  `command -v claude opencode` finds nothing; no `~/.claude`, no `~/.config/opencode`;
  no Claude Code extension in code-server; 0 warnings.
- [ ] **claude**: init arguments `INIT_PROFILE=claude`, with the variables of action 1
  below. Expect: the same pod as before profiles existed (`doctor.sh` as in phase 3).
- [ ] **albert**: init arguments `INIT_PROFILE=albert INIT_ALBERT_VSCODE=1`, Vault
  secret with `ALBERT_API_KEY`. Expect: `opencode --version` works in a new terminal;
  `echo ${ALBERT_API_KEY:+set}` prints `set`; `opencode` answers a prompt with the
  Albert model; the OpenCode extension is listed in code-server. Also one start without
  the secret: the log shows `SKIP  albert: ALBERT_API_KEY is not set`.

Success criterion: the three boxes ticked, and the Albert and OpenCode rows of the
README status table dated as vérifié, or an issue for each that fails.

## Human actions, in order

1. **Set the variables before merging #2.** In the service configuration (init
   arguments or a Vault secret), set `INIT_CONFIG_REPO=owner/name` and
   `INIT_UV_SYNC_DIRS=/path/a:/path/b`, plus `INIT_CLAUDE_PERSIST_DIR` if the
   configuration repository does not create the `~/.claude` link itself. Without them the
   next pod start skips the configuration clone and `uv sync`: both became opt-in when
   the private names left this repository.
2. **Merge #2, then #3** (`gh pr merge 2 --merge --delete-branch`, then the same for 3;
   GitHub retargets #3 to `main` once the first branch is deleted).
3. **Run phase 3** on a second service and report which rows fail.
4. **Renew the pod's S3 keys** before any restore: `restore-data.sh` exits 4 with a
   hint when they are refused, and `doctor.sh` reports them as FAIL.

## Decisions waiting for the owner

Each has a recommendation; none blocks the merge.

1. **Where the `INIT_*` values live.**
   Options: (a) the init arguments field of the service; (b) a Vault secret, exported
   as variables before the script runs (lu, from the image's start script); (c) a saved
   service configuration.
   Recommendation: (b) for anything that names a private repository or a path, so it
   never appears in a launch URL; (a) only for flags such as `--strict`.
2. **Where GROBID lives.**
   Options: (a) the persistent work volume (about 2 GB, installed once); (b) rebuilt at
   each start (slow, needs the network); (c) an archive on S3 restored on demand.
   Recommendation: (a), as proposed in ADR 0002. Accept the ADR or amend it.
3. **Restore at pod start.**
   Options: (a) keep `restore-data.sh` manual; (b) `init.sh` restores a list of
   `prefix=directory` pairs from a variable when the destination is missing.
   Recommendation: (a) until phase 3 has passed, then (b) behind a new opt-in variable.
   Needed from the owner for (b): the prefix-to-directory mapping, kept out of this tree.
4. **Which ref pods follow.**
   Options: (a) `main`; (b) a tag, moved by hand after each acceptance run.
   Recommendation: (b) once phase 3 has passed once; until then (a) is simpler.
5. **GROBID as a background service** (start at pod start, stop command).
   Options: (a) manual `install-grobid.sh start`; (b) an opt-in `init.sh` step.
   Recommendation: (a); it is needed by few projects and costs memory.
6. **Installer integrity.**
   Options: (a) pinned versions only, as now; (b) pinned versions plus sha256 for the uv
   and Claude Code installers, as `install-grobid.sh` already allows for its archives.
   Recommendation: (b) when pods follow a tag, since a pin then changes rarely.
7. **History rewrite.** Commits older than #2 on `main` carry a non-noreply e-mail
   address and a private repository name.
   Options: (a) leave them; (b) rewrite and force-push `main`; (c) recreate the
   repository from the current tree.
   Recommendation: (b), after #2 and #3 are merged and with explicit approval for that
   push; the values stay in forks and caches made before it either way.

## Next agent tasks

Each one is a `feature/<name>` branch and a pull request; done means CI green plus the
criterion given.

- **doctor: skip the link check without a value.** `doctor.sh` reports FAIL when
  `~/.claude` is not a link even without `--persist`, against its own usage text.
  Done: a stub test shows SKIP without the option and FAIL with it.
- **restore: directory markers.** `restore-data.sh --apply` exits 1 on a count mismatch
  when the prefix holds zero-byte objects whose key ends with `/`.
  Done: a stub test with such a listing exits 0 and still fails on a real mismatch.
- **grobid: interrupted extraction.** A half-extracted JDK or GROBID tree is taken as
  present on the next run. Done: extraction goes to a temporary directory renamed at the
  end, with a test that simulates the interruption.
- **Acceptance record.** After the owner's phase 3 run, update the README status table
  (date each row) and open one issue per failing row. Done: no row is "non vérifié"
  without an issue.
- **Decisions 3, 5, 6** once taken: one pull request each, with an ADR when an option
  other than the recommended one is chosen.

## Resuming after the checkout is deleted

This repository holds no data and no state outside git: clone it again and nothing is
lost. The open work is entirely in the pull requests listed above.

- Checks: `bash tests/run.sh`, `bash tests/check-public.sh`, and shellcheck as described
  in the README. They need no network and never touch the real home.
- Read-only look at a live pod: `bash doctor.sh` and `bash init.sh --dry-run`.
- Project data of the other repositories is not here. It is restored with
  `restore-data.sh SOURCE DEST` (dry run unless `--apply`), where the source URI comes
  from the owner: bucket and prefix names are never written in this tree.
- A GROBID installation is rebuilt with `install-grobid.sh install` under
  `GROBID_PREFIX`; nothing in it needs a backup.
