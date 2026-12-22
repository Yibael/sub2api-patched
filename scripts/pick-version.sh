#!/usr/bin/env bash
# Arguments: upstream tag, revision, published tags (one per line on stdin).
# Never republish an existing version or move latest backwards.
set -euo pipefail
upstream=$1
revision=$2
number='(0|[1-9][0-9]{0,8})'
base="v$number\\.$number\\.$number"
if [[ ! $upstream =~ ^$base$ || ! $revision =~ ^[1-9][0-9]{0,8}$ ]]; then
  echo "Expected vX.Y.Z and a positive patch revision" >&2
  exit 1
fi
tag="$upstream-p$revision"
skip=false
while IFS= read -r other; do
  [[ $other =~ ^$base-p[1-9][0-9]{0,8}$ ]] || continue
  if [[ $(printf '%s\n' "$tag" "$other" | sort -V | tail -1) == "$other" ]]; then
    skip=true
  fi
done
echo "skip=$skip"
echo "tag=$upstream"
echo "release=$tag"
echo "version=${tag#v}"
