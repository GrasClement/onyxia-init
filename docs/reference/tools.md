# Optional tools

Run by hand from a clone; none is part of the start path. Each has `--help`.

| Script | Purpose |
|---|---|
| `doctor.sh` | Read-only check of a pod: tools, gh login, `~/.claude` links, MCP server, GROBID, S3 credentials. Exit status is the number of failed checks. |
| `restore-data.sh` | Copies an S3 prefix into a directory with the aws CLI and the S3 keys of the pod. |
| `register-mcp.sh` | Registers an MCP server in Claude Code unless the name already exists. |
| `install-grobid.sh` | Installs GROBID 0.9.1 and a JDK 21 under a prefix; starts it in the foreground. |


How to use them: [check a pod](../how-to/check-a-pod.md),
[restore data](../how-to/restore-data-from-s3.md),
[register an MCP server](../how-to/register-an-mcp-server.md),
[keep a heavy tool such as GROBID](../how-to/keep-a-heavy-tool.md).
