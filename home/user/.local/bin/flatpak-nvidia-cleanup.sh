#!/usr/bin/env bash
# Remove Flatpak NVIDIA GL extensions that don't match the installed driver.
#
# Flatpak installs org.freedesktop.Platform.GL(32).nvidia-<version> for every
# driver version you ever had, but never removes the old ones.
#
# Kept: the version of the currently loaded driver module and the version of
# the installed module on disk (they differ after a driver update, before reboot).
#
# Usage: flatpak-nvidia-cleanup.sh [-n|--dry-run] [-y|--yes]

set -euo pipefail

dry_run=0
assume_yes=0
for arg in "$@"; do
    case "$arg" in
        -n|--dry-run) dry_run=1 ;;
        -y|--yes)     assume_yes=1 ;;
        -h|--help)    sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "Unknown option: $arg" >&2; exit 2 ;;
    esac
done

# Versions to keep, as Flatpak spells them (dots -> dashes).
keep=()
loaded=$(cat /sys/module/nvidia/version 2>/dev/null || true)
on_disk=$(modinfo -F version nvidia 2>/dev/null || true)
for v in "$loaded" "$on_disk"; do
    [[ -n "$v" && " ${keep[*]-} " != *" ${v//./-} "* ]] && keep+=("${v//./-}")
done

if [[ ${#keep[@]} -eq 0 ]]; then
    echo "Could not determine the NVIDIA driver version; not removing anything." >&2
    exit 1
fi

echo "Driver version(s) to keep: $(printf '%s ' "${keep[@]}" | tr - .)"

# Collect stale extensions per installation.
system_refs=()
user_refs=()
while IFS=$'\t' read -r app branch inst; do
    [[ "$app" =~ ^org\.freedesktop\.Platform\.GL(32)?\.nvidia-(.+)$ ]] || continue
    ver="${BASH_REMATCH[2]}"
    for k in "${keep[@]}"; do
        [[ "$ver" == "$k" ]] && continue 2
    done
    ref="$app//$branch"
    case "$inst" in
        system) system_refs+=("$ref") ;;
        user)   user_refs+=("$ref") ;;
    esac
done < <(flatpak list --runtime --columns=application,branch,installation)

if [[ ${#system_refs[@]} -eq 0 && ${#user_refs[@]} -eq 0 ]]; then
    echo "Nothing to clean up."
    exit 0
fi

echo "Stale NVIDIA extensions:"
for r in "${system_refs[@]}"; do echo "  [system] $r"; done
for r in "${user_refs[@]}";   do echo "  [user]   $r"; done

if [[ $dry_run -eq 1 ]]; then
    echo "Dry run: nothing removed."
    exit 0
fi

if [[ $assume_yes -eq 0 ]]; then
    read -r -p "Remove these? [y/N] " answer
    [[ "$answer" =~ ^[Yy]$ ]] || { echo "Aborted."; exit 0; }
fi

if [[ ${#system_refs[@]} -gt 0 ]]; then
    sudo flatpak uninstall --system -y "${system_refs[@]}"
fi
if [[ ${#user_refs[@]} -gt 0 ]]; then
    flatpak uninstall --user -y "${user_refs[@]}"
fi

echo "Done."
