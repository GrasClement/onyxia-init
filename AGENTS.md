# AGENTS.md

Rules for anyone, human or agent, changing this repository.

## This repository is public

- No personal data and nothing that identifies the owner's other work: no names, logins,
  e-mail addresses, bucket names, private repository names, internal URLs, tokens.
  One exception, at the owner's request: the copyright line of `LICENSE`.
- Every such value is read from an environment variable or an argument. Examples use
  placeholders (`<owner>`, `owner/repo`).
- `bash tests/check-public.sh` must pass before a commit. Names it cannot know can be
  given locally in `PUBLIC_GUARD_EXTRA` (a regex, never committed).
- Never read `.env`, `secret/`, `secrets/` or credential files, and never print the value
  of a token variable. Test for presence only (`[ -n "${VAR:-}" ]`).

## Changing scripts

- `init.sh` is fetched and piped to bash at each pod start: it stays one self-contained
  file, re-runnable, with every side effect behind `run` so that `--dry-run` is exact.
  A new step is skipped unless its variable is set.
- Pods execute `main`. Work on `feature/<name>`, open a pull request, merge when CI is green.
- Before a pull request: `bash tests/run.sh`, shellcheck and the guard (commands in `CONTRIBUTING.md`).
  Tests never touch the real home: they use `tests/lib.sh` (throwaway HOME, stubbed PATH).
- Do not test against a live pod except with `--dry-run` or a read-only command.

## Documentation

- English, after Diátaxis: `docs/tutorials`, `docs/how-to`, `docs/reference`, decisions in
  `docs/adr`; one purpose per page, listed in `docs/README.md`. Commands of the tutorial are run
  before it changes.
- `CHANGELOG.md` (Keep a Changelog) gets a line under `[Unreleased]`.
- Choices and rejected alternatives go in `docs/adr/NNNN-*.md`, indexed in `docs/adr/README.md`.
- Facts about the platform or external services carry a status: **verified** (tested, with
  the date), **read** (read in code or docs, not run) or **not verified**, in
  `docs/reference/verified-facts.md`.
