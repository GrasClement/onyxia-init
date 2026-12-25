# 0001. One self-contained start script, configured by variables

Status: Accepted (2026-12-22)

## Context

Onyxia fetches one URL and pipes it to bash with the arguments field appended (read, image
start script). The script therefore cannot rely on sibling files. The repository is
public while the things it sets up are private: a configuration repository, project
directories, bucket names. The earlier version hardcoded an account and a repository
name, ran `uv sync` in every project and `chown -R` on the whole home at each start, and
could not be exercised without changing a live pod.

## Decision

- `init.sh` stays one file, organised as named steps run by a `main` function.
- Every name or path comes from an `INIT_*` environment variable or an
  `INIT_NAME=VALUE` argument. A step whose variable is unset is skipped.
- Side effects go through a `run` wrapper so that `--dry-run` prints them instead.
- Failures are warnings, counted; the exit status stays 0 unless `--strict`, because the
  effect of a non-zero status on service start-up is not known (not verified).
- Anything heavy or occasional (data restore, GROBID, MCP registration, diagnostics) is
  a separate script run by hand from a clone, not part of the start path.
- State that must survive a pod lives on the persistent work volume or on S3; the pod
  disk (home outside the work volume) is treated as disposable.
- Tests replace every external command by a stub on a restricted PATH with a throwaway
  HOME; a guard script rejects identifiers and token shapes in tracked files.

## Alternatives rejected

- **Several sourced modules.** Would need a clone before the script can run, and a second
  fetch that can fail half-way.
- **A configuration file in the repository.** Would put private names in a public tree.
- **`set -e`.** One failed optional step (an extension missing from the registry) would
  stop the steps after it; a warning count gives the same signal without that cost.
- **`chown -R` of the home when root.** Walks the whole persistent volume at each start;
  running child commands as the service user makes it unnecessary.
- **bats.** Not installed on the image; plain bash with stubs needs nothing.

## Consequences

- The owner must set `INIT_CONFIG_REPO`, `INIT_UV_SYNC_DIRS` and, if wanted,
  `INIT_CLAUDE_PERSIST_DIR` in the service configuration: defaults do nothing.
- Values passed through the arguments field cannot contain spaces.
- The root code path is covered by stubs only.
