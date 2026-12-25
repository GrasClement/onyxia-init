# Roadmap

Goal: a fresh pod becomes a working environment without manual steps, from this
repository plus variables that only the owner knows.

This file is the handoff: it is enough to resume from a fresh clone. Read `AGENTS.md`
first (the repository is public), then `CHANGELOG.md` and `docs/adr/`.

## State (2026-12-25)

- Pods execute `main`. Everything described below is merged (pull requests #2, #3, #4, #6
  and #7).
- The `claude` profile passed on a fresh pod: 0 warnings, `doctor.sh` 0 failed checks. The
  `none`, `albert` and `datalab` profiles have not been started on a pod yet.
  `docs/reference/verified-facts.md` says what is **verified**, **read** and **not verified**.
- The image now ships OpenCode and its extension, and the platform adds a configuration for
  its LLM service, which changes what `none` and `albert` can expect (phase 4).

## Phase 1: safe, parametrised start script (done, 2026-12-22)

Success criterion: no identifier in the tree (`tests/check-public.sh`), shellcheck clean,
`tests/run.sh` green, `init.sh --dry-run` changes nothing on a live pod.

## Phase 2: optional tools (done, 2026-12-23)

Standalone scripts, run by hand from a clone: `doctor.sh` (read-only checks),
`restore-data.sh` (S3 restore), `install-grobid.sh`, `register-mcp.sh`.

Success criterion: each has a dry run, stub tests, and a documentation page; `doctor.sh`
runs on a live pod.

## Phase 3: fresh-pod acceptance (`claude` profile passed 2026-12-25)

Start a service with the `INIT_*` variables set, then run `doctor.sh`. Done from `main`
with `INIT_CONFIG_REPO` only; `claude-link` and `uv-sync` were skipped, their variables
being unset.

Success criterion: the "not verified" rows of
`docs/reference/verified-facts.md` become
"verified" with a date, or an issue is opened for each one that fails.

## Phase 4: setup profiles (`none`, `albert` and `datalab` need the owner)

`INIT_PROFILE=none|claude|albert|datalab`, see `docs/how-to/configure-a-service.md` and ADR 0003. For
each run, start a
new service whose init URL points at `main`, then read the first lines
of the init log (`[init] profile ...`) and the warning count.

- [ ] **none**: init arguments `INIT_PROFILE=none`. Expect: uv, gh and git set up;
  `command -v claude` finds nothing; no `~/.claude`; no Claude Code extension in
  code-server; 0 warnings. OpenCode, its extension and `~/.config/opencode/opencode.jsonc`
  are there: they come from the image and the platform.
- [x] **claude** (2026-12-25, default profile, `INIT_CONFIG_REPO` set): the same pod as
  before profiles existed, `doctor.sh` 0 failed checks.
- [ ] **albert**: init arguments `INIT_PROFILE=albert INIT_ALBERT_VSCODE=1`, Vault
  secret with a valid `ALBERT_API_KEY`. Expect: `opencode --version` works in a new
  terminal; `echo ${ALBERT_API_KEY:+set}` prints `set`;
  `opencode run "hi"` gets an answer from the Albert model; the OpenCode extension
  is listed in code-server. Also one start without the secret: the log shows
  `SKIP  albert: ALBERT_API_KEY is not set`.
- [ ] **datalab**: init arguments `INIT_PROFILE=datalab`, *AI Assistant* enabled. Expect: the
  log shows `OK    datalab`; `opencode run "hi"` gets an answer. Best done by following
  `docs/tutorials/first-service.md` word for word, noting each field name that differs.

Success criterion: the four boxes ticked, and the Albert and OpenCode rows of
`docs/reference/verified-facts.md` dated as verified, or an issue for each that fails.

## Human actions, in order

1. **Run `none`, `albert` and `datalab`** (phase 4), each on a new service. The Albert key of
   the Vault secret, replaced on 2026-12-25, works; only a pod started since then receives it.
2. **Set `INIT_UV_SYNC_DIRS`** (and `INIT_CLAUDE_PERSIST_DIR` if the configuration
   repository does not make the `~/.claude` links) if those steps are wanted: they were
   skipped on 2026-12-25. Several variables go in the same arguments field, separated by
   one space.
3. **S3 keys** expire after 7 days: renew them before a later restore.

## Decisions waiting for the owner

Each has a recommendation; none blocks the merge.

1. **Where the `INIT_*` values live.**
   Options: (a) the init arguments field of the service; (b) a Vault secret, exported
   as variables before the script runs (read, from the image's start script); (c) a saved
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
7. **History rewrite.** Done: on 2026-12-25 no commit of `main` holds a personal e-mail
   address or a private repository name (verified). The pages of old pull requests on GitHub are
   not covered by a rewrite.

## Next agent tasks

Each one is a `feature/<name>` branch and a pull request; done means CI green plus the
criterion given.

- **One-click link in the tutorial.** The launcher accepts the form fields in its URL, for
  example `init.personalInit=«<url>»` and `autoLaunch=true` (read, code of another project).
  Done: a link that opens the form filled in for the `datalab` profile, tried on a real
  account, replaces step 1 of the tutorial.
- **doctor: skip the link check without a value.** `doctor.sh` reports FAIL when
  `~/.claude` is not a link even without `--persist`, against its own usage text.
  Done: a stub test shows SKIP without the option and FAIL with it.
- **restore: directory markers.** `restore-data.sh --apply` exits 1 on a count mismatch
  when the prefix holds zero-byte objects whose key ends with `/`.
  Done: a stub test with such a listing exits 0 and still fails on a real mismatch.
- **grobid: interrupted extraction.** A half-extracted JDK or GROBID tree is taken as
  present on the next run. Done: extraction goes to a temporary directory renamed at the
  end, with a test that simulates the interruption.
- **Acceptance record.** After the owner's phase 4 runs, update
  `docs/reference/verified-facts.md` (date each row) and open one issue per failing row. Done: no row is "not verified"
  without an issue.
- **Decisions 3, 5, 6** once taken: one pull request each, with an ADR when an option
  other than the recommended one is chosen.

## Resuming after the checkout is deleted

This repository holds no data and no state outside git: clone it again and nothing is
lost. The open work is the phases and tasks above, plus any open pull request.

- Checks: `bash tests/run.sh`, `bash tests/check-public.sh`, and shellcheck as described
  in `CONTRIBUTING.md`. They need no network and never touch the real home.
- Read-only look at a live pod: `bash doctor.sh` and `bash init.sh --dry-run`.
- Project data of the other repositories is not here. It is restored with
  `restore-data.sh SOURCE DEST` (dry run unless `--apply`), where the source URI comes
  from the owner: bucket and prefix names are never written in this tree.
- A GROBID installation is rebuilt with `install-grobid.sh install` under
  `GROBID_PREFIX`; nothing in it needs a backup.
