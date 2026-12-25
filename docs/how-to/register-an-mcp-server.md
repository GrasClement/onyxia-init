# Register an MCP server in Claude Code

From a clone of this repository, for a server that is an entry point of a `uv` project:

```
bash register-mcp.sh <name> -- uv run --directory "$PROJECT_DIR" --env-file "$ENV_FILE" <entry-point>
```

The command after `--` is stored as given; the env file it names is not read. Nothing is done if
the name is already registered.
