#!/bin/sh
# Default to a plan. Never activate an entire desktop by wildcard.
set -eu
cd "$(dirname "$0")"
case "${1:-}" in
  -m|--mac) shift; set -- mac "$@" ;;
  -l|--linux) shift; set -- cachy "$@" ;;
esac
exec python3 workstation.py "$@"
