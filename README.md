# onyxia-init

Init script for Onyxia VSCode (code-server) services: it makes a fresh pod usable again
after each start. One self-contained file, safe to re-run, no secret and no personal
name inside: everything specific comes from the environment or from arguments.

**New to Onyxia? Start with the tutorial:
[Our first ready-to-use VS Code service](docs/tutorials/first-service.md).**

## In short

In the service form, give the address of the script and choose a profile:

```
https://raw.githubusercontent.com/<owner>/onyxia-init/main/init.sh
INIT_PROFILE=datalab
```

| Profile | You get, besides editor settings, extensions, `uv` and `gh` | You provide |
|---|---|---|
| `none` | nothing more | nothing |
| `datalab` | OpenCode with the AI models of the platform | nothing |
| `claude` (default) | Claude Code, and your own configuration repository if you name one | a Claude account |
| `albert` | OpenCode with [Albert API](https://ia.numerique.gouv.fr/outils-ia/albert-api/) | an Albert API key |

## Documentation

| You want to | Read |
|---|---|
| learn, starting from nothing | [tutorial](docs/tutorials/first-service.md) |
| set up a profile, renew S3 keys, restore data… | [how-to guides](docs/README.md#how-to-guides) |
| look up a step, a variable or a script | [reference](docs/README.md#reference) |
| know why it is made this way | [decision records](docs/adr/README.md) |
| change something | [CONTRIBUTING.md](CONTRIBUTING.md), [ROADMAP.md](ROADMAP.md), [CHANGELOG.md](CHANGELOG.md) |

## Licence

MIT, see [LICENSE](LICENSE). The tools it downloads have their own licences.
