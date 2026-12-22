#!/bin/sh
set -eu

cd "$(dirname "$0")/.."

PATTERN='((sk-(ant-)?|gh[pousr]_)[A-Za-z0-9_-]{20,}|github_pat_[A-Za-z0-9_]{20,}|(AKIA|ASIA)[0-9A-Z]{16}|-----BEGIN ([A-Z0-9]+ )*PRIVATE KEY-----)'

scan() {
  git grep "$@" -q -I -E -e "$PATTERN" -- . ':(exclude)scripts/scan-secrets.sh' && status=0 || status=$?
  case "$status" in
    0)
      echo "Potential secret found. Review staged, tracked, and unignored files locally before committing." >&2
      exit 1
      ;;
    1)
      ;;
    *)
      echo "Secret scan could not complete." >&2
      exit "$status"
      ;;
  esac
}

scan
scan --cached
scan --untracked
echo "No high-confidence secret pattern found."
