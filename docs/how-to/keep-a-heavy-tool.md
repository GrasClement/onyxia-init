# Keep a heavy tool across restarts

For a tool that is too long to download or build at each start, and that `init.sh` does not
install. If it installs in seconds, use `uv tool install` or your project's dependencies instead.

1. Install it under the work volume, for example `~/work/.opt/<tool>`. What is elsewhere on
   the pod is lost at each restart. Deleting the service deletes the work volume too.
2. Point its caches there as well (`GRADLE_USER_HOME`, `HF_HOME`...), and check the space
   left with `df -h ~/work`: some services have 10 GB only.
3. Start it by hand when you need it, in its own terminal; Ctrl+C stops it.

## Example: GROBID

[GROBID](https://github.com/kermitt2/grobid) extracts text and references from PDF articles. It
needs a JDK and takes about 4 GB with its build cache. From a clone of this repository:

```
GROBID_PREFIX="$HOME/work/.opt" bash install-grobid.sh install
GROBID_PREFIX="$HOME/work/.opt" bash install-grobid.sh start
```

The first `start` compiles and needs the network. From another terminal,
`bash install-grobid.sh status` says whether it answers.
