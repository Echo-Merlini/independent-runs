#!/bin/sh
# Stand-in for util-linux unshare on a kernel without user namespaces (Synology 4.4).
# Drops the namespace flags and execs the command after "--". Network isolation is
# provided by the container itself (docker --network none), shown in environment.log.
while [ $# -gt 0 ] && [ "$1" != "--" ]; do shift; done
[ "$1" = "--" ] && shift
exec "$@"
