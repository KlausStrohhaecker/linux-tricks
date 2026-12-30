#!/bin/bash
# Cleans up permissions after copying files from a Windows disk:
#   - files:             removes the executable flag for everyone
#   - files and folders: removes write access for group and others
# Folders keep their executable flag, because it is needed to open them.
# Symbolic links are not followed; other mounted disks are skipped.
#
# Shows a warning and asks before changing anything.
#
# Usage: clean-permissions.sh [-n] [-y] FOLDER...
#   -n   only show how much would change
#   -y   do not ask (for use in other scripts)

usage() { echo "Usage: $(basename "$0") [-n] [-y] FOLDER..."
  echo "  -n   only show how much would change"
  echo "  -y   do not ask (for use in other scripts)"; }

dry=false
yes=false
while getopts "nyh" opt; do
  case $opt in
    n) dry=true ;;
    y) yes=true ;;
    h) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
  esac
done
shift $((OPTIND - 1))
[ $# -gt 0 ] || { usage >&2; exit 2; }

count() { find "$@" -printf x | wc -c; }

status=0
for arg in "$@"; do
  dir=$(realpath -e -- "$arg") && [ -d "$dir" ] || { echo "Not a folder: $arg" >&2; status=1; continue; }

  # Programs live in these places, so never strip them there.
  case "$dir/" in
    //|"$HOME/"|"$HOME/.local/"*|/bin/*|/boot/*|/dev/*|/etc/*|/lib*|/opt/*|/proc/*|/root/*|/run/*|/sbin/*|/sys/*|/usr/*|/var/*|/home/)
      echo "Refusing to change: $dir" >&2; status=1; continue ;;
  esac

  echo "$dir"
  exec_n=$(count "$dir" -xdev -type f -perm /111)
  write_n=$(count "$dir" -xdev \( -type f -o -type d \) -perm /022)
  echo "  executable files:             $exec_n"
  echo "  writable by group or others:  $write_n"
  if [ "$exec_n" -eq 0 ] && [ "$write_n" -eq 0 ]; then echo "  nothing to do"; continue; fi
  $dry && continue

  if ! $yes; then
    echo
    echo "  WARNING: this changes everything in this folder and all its subfolders."
    echo "  Programs and scripts in it will no longer start, and other users"
    echo "  lose write access. There is no undo."
    if [ ! -t 0 ]; then
      echo "  No terminal to ask on, nothing changed. Use -y to skip the question." >&2; status=1; continue
    fi
    read -r -p "  Continue? [y/N] " answer
    case $answer in
      y|Y|yes|Yes|YES) ;;
      *) echo "  Cancelled, nothing changed."; status=1; continue ;;
    esac
  fi

  find "$dir" -xdev -type f -perm /111 -exec chmod a-x {} + || status=1
  find "$dir" -xdev \( -type f -o -type d \) -perm /022 -exec chmod go-w {} + || status=1

  left=$(count "$dir" -xdev \( -type f -perm /111 -o \( -type f -o -type d \) -perm /022 \))
  if [ "$left" -eq 0 ]; then echo "  done"
  else echo "  $left items could not be changed" >&2; status=1; fi
done
exit $status
