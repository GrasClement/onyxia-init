# Roadmap

Goal: a fresh pod becomes a working environment without manual steps, from this
repository plus variables that only the owner knows.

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

## Open decisions

- Where the `INIT_*` values live: init arguments field or Vault secret.
- Where GROBID lives (persistent volume, rebuilt at each start, or an archive on S3):
  ADR 0002 proposes the persistent volume.
- Which S3 prefixes are restored into which directories on a fresh pod, and whether
  `init.sh` should do it at start when the destination is missing.
- Whether pods should follow a tag instead of `main`.
