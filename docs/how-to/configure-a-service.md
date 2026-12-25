# Configure a service

Choose what `init.sh` installs in a new VS Code service. If this is your first service, follow
the [tutorial](../tutorials/first-service.md) instead.

## Fill in the two init fields

In Onyxia, *My account > Service configuration > Init script*, give the raw URL of
`init.sh` on `main`:

```
https://raw.githubusercontent.com/<owner>/onyxia-init/main/init.sh
```

and, in the arguments field, the variables you need as `INIT_NAME=VALUE` words
(no spaces in values), separated by one space; a list inside a value uses colons:

```
INIT_CONFIG_REPO=<owner>/<config-repo> INIT_UV_SYNC_DIRS=/home/onyxia/work/<project-a>:/home/onyxia/work/<project-b>
```

A variable exported in the pod environment works too.

## Know what stays manual

A service has its own work volume: a new service starts with an empty one. The init script
then redoes everything that can be automated; three things stay manual.

| Automatic at each start | By hand, once per new service |
|---|---|
| extensions, `gh`, Claude Code, the configuration repository and its installer (needs `INIT_CONFIG_REPO`), `uv sync` (needs `INIT_UV_SYNC_DIRS`) | `claude` login in the browser |
| `gh` authentication, from the Git profile connected in the Onyxia account | each project's `.env`, from its `.env.example` |
| S3 keys, valid 7 days (injected by Onyxia, not by this script) | `uv sync` with the extras a project needs |

With no init argument, the configuration repository and `uv sync` are skipped.

## Set up a profile

What each profile runs is in the [reference](../reference/init.md#profiles). Below, *init URL* and *init arguments* are the two init fields of the service
configuration, and a *Vault secret* is a secret created under *My secrets* and named in
the service's Vault field, whose keys the service exports as environment variables. The
image also writes them in clear to `/etc/environment` on the pod disk. While a branch is
under test, put the branch name in place of `main` in the URL.

### `none`: development tools only

This script adds no AI tool and no AI configuration: no Claude Code, no `~/.claude` link,
no configuration repository, no OpenCode, and the Claude Code extension is left out of the
default extension list. The platform brings its own, which this script does not remove:
OpenCode and the OpenCode and Continue extensions (in the image), and their configuration
for the platform's LLM service. To start without that configuration, turn off *AI Assistant >
Enable AI assistant tools* in the service form (read, chart).

| Setting | Value |
|---|---|
| init URL | `https://raw.githubusercontent.com/<owner>/onyxia-init/main/init.sh` |
| init arguments | `INIT_PROFILE=none` (plus `INIT_UV_SYNC_DIRS=/path/a:/path/b` if wanted) |
| Vault secret | none needed |

### `claude`: Claude Code and a configuration repository

| Setting | Value |
|---|---|
| init URL | `https://raw.githubusercontent.com/<owner>/onyxia-init/main/init.sh` |
| init arguments | `INIT_PROFILE=claude` (or nothing: it is the default) |
| Vault secret | `INIT_CONFIG_REPO=owner/name`, `INIT_UV_SYNC_DIRS=/path/a:/path/b`, and `INIT_CLAUDE_PERSIST_DIR=/path` unless the configuration repository's installer makes the `~/.claude` links itself |
| Git token | saved in the Onyxia account, with read access to the configuration repository |

### `albert`: Albert API through OpenCode

[Albert API](https://ia.numerique.gouv.fr/outils-ia/albert-api/) is the generative AI
API of the French State, operated by the DINUM, with an OpenAI-compatible interface.
The profile installs [OpenCode](https://opencode.ai) (a terminal coding agent) unless the
image already has it, and declares Albert as its provider in
`~/.config/opencode/opencode.json` (mode 600). That file names the variable, not
the key: OpenCode reads `ALBERT_API_KEY` from the environment of the terminal it runs in.
Without the variable the `albert` step prints `SKIP` and writes nothing; OpenCode is still installed.

| Setting | Value |
|---|---|
| init URL | `https://raw.githubusercontent.com/<owner>/onyxia-init/main/init.sh` |
| init arguments | `INIT_PROFILE=albert` (plus `INIT_ALBERT_VSCODE=1` for the VS Code extension) |
| Vault secret | `ALBERT_API_KEY=<your key>`, a key created on the Albert playground |

Onyxia has two places for an AI key. Only the first works with Albert:

| Place | Who uses the key | Albert |
|---|---|---|
| *My secrets*, a secret named in the service's Vault field | the pod: any program started in it | works |
| *My account > AI*, a provider you add | first your browser, to list the models | fails: the Albert API refuses requests from a browser |

Optional variables: `INIT_ALBERT_MODEL` (default `deepseek-v4-flash`; `gpt-oss-120b`
is also declared), `INIT_ALBERT_BASE_URL` (default
`https://albert.api.etalab.gouv.fr/v1`), `INIT_OPENCODE_VERSION`,
`INIT_ALBERT_VSCODE_EXTENSION` (default `sst-dev.opencode`, from Open VSX).

Then, in a terminal of the pod: `opencode`. When the platform wrote its own
`~/.config/opencode/opencode.jsonc`, the step removes its default model, which would win over
Albert, and keeps its provider: `opencode run -m "<provider>/<model>" "<prompt>"` still
reaches it.

Keys already in `opencode.json` win over the defaults, as for the code-server settings, so
an edited value survives a re-run; delete the file to start again from the defaults.

### `datalab`: the models of the platform, through OpenCode

No key to provide: with *AI Assistant* enabled in the service form, the platform writes
`~/.config/opencode/opencode.jsonc` with its models and their key before this script runs.
The profile installs OpenCode if the image lacks it and checks that this file is there;
without it the `datalab` step prints a `WARN`.

| Setting | Value |
|---|---|
| init URL | `https://raw.githubusercontent.com/<owner>/onyxia-init/main/init.sh` |
| init arguments | `INIT_PROFILE=datalab` |
| service form | *AI Assistant > Enable AI assistant tools* on |
| Vault secret | none needed |
