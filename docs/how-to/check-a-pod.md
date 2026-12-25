# Check a pod

From a clone of this repository; nothing is changed on the pod:

```
bash doctor.sh --mcp <name> --grobid http://localhost:8070 --s3 "$RESTORE_S3_URI"
```

Leave out the options you do not need: their checks print `SKIP`. The exit status is the number
of `FAIL` lines.
