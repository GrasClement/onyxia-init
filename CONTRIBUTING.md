# Contributing

Rules for changes are in [AGENTS.md](AGENTS.md); they apply to people too. Before a pull request:

```
bash tests/run.sh                                        # stubs, throwaway HOME
uvx --from shellcheck-py shellcheck -x ./*.sh tests/*.sh
bash tests/check-public.sh                               # no secret, no personal name
bash init.sh --dry-run                                   # on a pod: prints, changes nothing
```

CI runs the first three on each pull request. Pods execute `main` directly: merge through
a pull request with green CI.
