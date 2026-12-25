# Renew the S3 keys of a service

To renew expired S3 keys without a new service: paste the `~/.aws/credentials` script shown by
Onyxia in a terminal, then open a new terminal, where `env.sh` drops the expired variables.
Processes already running (notebooks, Claude Code) keep the old keys until restarted.
A new service gets new keys, which is the simplest way when nothing has to be kept.

To check the keys, see [Check a pod](check-a-pod.md).
