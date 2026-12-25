# Restore data from S3

From a clone of this repository. List first, then copy:

```
bash restore-data.sh "$RESTORE_S3_URI" "$RESTORE_DEST"            # dry run: lists, copies nothing
bash restore-data.sh --apply "$RESTORE_S3_URI" "$RESTORE_DEST"    # copies, then compares counts
```

The script never deletes, and refuses a non-empty destination unless `--force`. It prints the
object count and bytes of the source, then of the destination: keep them as the
reference. Exit 4 means the credentials were refused: the ones a pod receives expire
(about a week, read), so restore early in the life of a pod or
[renew them](renew-s3-keys.md).
