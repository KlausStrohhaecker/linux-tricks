#!/usr/bin/env bash
# git-find-file.sh — find files by name (glob) across all branches of a git repo.
#
# Usage: git-find-file.sh [-l|-r] [-p] [-H] PATTERN
#   PATTERN  glob (* ? [...]) matched against the file NAME, e.g. 'ehc-midi-*.ioc',
#            or, with -p, against the full PATH, e.g. 'package/stm-firmware/**.ioc'
#            (with -p, * stays within one directory, ** crosses directories)
#   -l       local branches only
#   -r       remote branches only
#   -p       match PATTERN against the full path instead of the base name
#   -H       also search history: every commit (on any branch) that added,
#            modified or deleted a matching file, even if it is gone today
#
# Output: <branch>: <path>
#         with -H additionally: <commit> <date> <A|M|D> <path>
set -euo pipefail

usage() { sed -n '2,16p' "$0" | sed 's/^# \{0,1\}//'; exit 2; }

refs="refs/heads refs/remotes"
fullpath=0
history=0
while getopts "lrpHh" opt; do
  case $opt in
    l) refs="refs/heads" ;;
    r) refs="refs/remotes" ;;
    p) fullpath=1 ;;
    H) history=1 ;;
    *) usage ;;
  esac
done
shift $((OPTIND - 1))
[ $# -eq 1 ] || usage

# glob -> anchored ERE (escape regex chars, then ** -> .*, * -> [^/]*, ? -> [^/])
re=$(printf '%s' "$1" | sed -e 's/[.+(){}|^$\\]/\\&/g' \
                            -e 's/\*\*/\x01/g' -e 's/\*/[^\/]*/g' -e 's/\x01/.*/g' \
                            -e 's/?/[^\/]/g')
if [ $fullpath -eq 1 ]; then re="^${re}\$"; else re="(^|/)${re}\$"; fi

# Many branches share the same tree: scan each distinct tree only once.
declare -A cache
found=0
while read -r ref tree; do
  [[ $ref == */HEAD || $ref == origin ]] && continue
  if [[ -z ${cache[$tree]+x} ]]; then
    cache[$tree]=$(git ls-tree -r --name-only "$tree" | grep -E "$re" || true)
  fi
  if [[ -n ${cache[$tree]} ]]; then
    found=1
    sed "s|^|$ref: |" <<< "${cache[$tree]}"
  fi
done < <(git for-each-ref --format='%(refname:short) %(tree)' $refs)

if [ $history -eq 1 ]; then
  echo "--- history ---"
  out=$(git log --all --format='@%h %ad' --date=short --name-status --no-renames |
        RE="$re" awk -F'\t' '/^@/ {c=substr($0,2); next}
                             NF==2 && $2 ~ ENVIRON["RE"] {print c, $1, $2}')
  [ -n "$out" ] && { found=1; echo "$out"; }
fi

[ $found -eq 1 ] || { echo "no match for '$1'" >&2; exit 1; }
