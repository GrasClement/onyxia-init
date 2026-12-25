# 0002. Optional tools state where they write; GROBID on the persistent volume

Status: Proposed (2026-12-23). The scripts are in place; the location of GROBID is the
owner's call.

## Context

Three things a working pod needs are heavy or depend on private names: data restored
from S3, a GROBID service (about 2 GB, plus a JDK and about 1.5 GB of build cache), and
an MCP server registration that points into a project directory. On the pod observed,
GROBID sat on the pod disk and would not survive a restart. The work
volume was 20 GB; the one of the pod checked on 2026-12-25 is 10 GB, so its size depends
on the service.
The S3 keys a pod receives expire (about a week, read).

## Decision

- Each tool is a standalone script with a dry run, outside the start path (ADR 0001).
- No tool has a default destination that hides a choice: `install-grobid.sh` requires
  `GROBID_PREFIX`, `restore-data.sh` requires a source URI and a destination.
- Proposed: install GROBID under the work volume, with its Gradle cache under the same
  prefix, so that a restart costs nothing. It is started by hand, in the foreground.
- `restore-data.sh` uses `aws s3 sync` without `--delete`, copies only with `--apply`,
  and prints counts on both sides as the parity reference.
- `doctor.sh` tests S3 credentials by listing a given prefix, never all buckets: that
  call timed out with valid keys (verified 2026-12-23).

## Alternatives rejected

- **GROBID rebuilt at each pod start.** Slow, needs the network, and the start path
  would depend on two external download sites.
- **GROBID as an archive on S3.** Fast, but unusable once the keys have expired, and one
  more copy to keep in step with the version.
- **The official container image.** No container runtime is installed in the pod
  (verified 2026-12-23: no docker, podman or nerdctl on the PATH).
- **Starting GROBID from `init.sh`.** It holds about 5 GB of memory (observed) whether
  or not the session needs it.
- **`mc` for the restore.** Not installed on the image; the aws CLI is, and it reads the
  endpoint from `AWS_ENDPOINT_URL`.

## Consequences

- About 3.5 GB of the work volume go to GROBID if the proposal is accepted.
- A restore is a manual step, to run while the keys are valid.
- Process management (background start, stop) is left to the user for now.
