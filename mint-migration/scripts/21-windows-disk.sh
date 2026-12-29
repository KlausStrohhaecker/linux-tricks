#!/bin/bash
# Prepares VirtualBox access to the real Windows disk.
#   sudo bash 21-windows-disk.sh
# Changes nothing on the Windows disk, it only reads the partition table.
# Run it again whenever the partitions on that disk have changed.
OLDUSER=ksl             # user name
MINT=27                 # Mint version this script was checked for
EFI=4c0f6e2f-2c2a-46e5-866a-4f7378ce4888     # PARTUUID, Windows boot partition
WIN=4d28623f-5a5d-4d6a-9e44-ba0afd40f85e     # PARTUUID, Windows drive C:
UUID=ade55197-0eb3-43ec-ac78-a49b46c6b3d8    # disk ID the VM settings expect
VM=w11vm-from-native-w11-disk
H="/home/$OLDUSER"; F="$H/win11vm.vmdk"; PT="$H/win11vm-pt.vmdk"
RULE=/etc/udev/rules.d/99-windisk.rules
L=/dev/disk/by-partuuid

die() { echo "PROBLEM  $1"; exit 1; }
RELEASE=$(sed -n 's/^RELEASE=//p' /etc/linuxmint/info)
[ "${RELEASE%%.*}" = "$MINT" ] || die "This is Mint $RELEASE, not $MINT."
[ "$(id -u)" = 0 ] || die "Please run with sudo."
[ -b "$L/$EFI" ] && [ -b "$L/$WIN" ] || die "Windows partitions not found."
P1=$(readlink -f "$L/$EFI"); P3=$(readlink -f "$L/$WIN")
DISK=/dev/$(lsblk -dno PKNAME "$P3")
[ -b "$DISK" ] && [ "$DISK" = "/dev/$(lsblk -dno PKNAME "$P1")" ] || die "The two partitions are not on one disk."
N1=$(cat "/sys/class/block/${P1##*/}/partition"); N3=$(cat "/sys/class/block/${P3##*/}/partition")
lsblk -nro MOUNTPOINTS "$DISK" | grep -qE '^(/|/boot.*|/home)$' && die "$DISK contains the running Linux system."
pgrep -u "$OLDUSER" -f "VirtualBoxVM.*$VM" >/dev/null && die "The virtual machine is running."
echo "Windows disk: $DISK ($(lsblk -dno MODEL,SIZE "$DISK" | xargs)), partitions $N1 and $N3"

# 1. access for your user, only to these two partitions
getent group windisk >/dev/null || groupadd windisk || die "group windisk"
id -nG "$OLDUSER" | tr ' ' '\n' | grep -qx windisk || usermod -aG windisk "$OLDUSER" || die "group membership"
cat > "$RULE" <<R || die "udev rule"
# VirtualBox access to the real Windows disk: only the boot partition and C:
SUBSYSTEM=="block", ENV{ID_PART_ENTRY_UUID}=="$EFI", GROUP="windisk", MODE="0660"
SUBSYSTEM=="block", ENV{ID_PART_ENTRY_UUID}=="$WIN", GROUP="windisk", MODE="0660"
R
udevadm control --reload && udevadm trigger --action=change "$P1" "$P3" && udevadm settle
for p in "$P1" "$P3"; do [ "$(stat -c '%G %a' "$p")" = "windisk 660" ] || die "access to $p was not set"; done
[ "$(stat -c %G "$DISK")" = disk ] || die "unexpected access to the whole disk $DISK"
echo "ok       access to $P1 and $P3 (group windisk)"

# 2. new disk file, made under a temporary name and checked before use
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT; export VBOX_USER_HOME="$TMP/vbox"
VBoxManage internalcommands createrawvmdk --filename "$TMP/win11vm.vmdk" --rawdisk "$DISK" \
  --partitions "$N1,$N3" --relative > "$TMP/log" 2>&1 || { cat "$TMP/log"; die "disk file not created"; }
VBoxManage internalcommands sethduuid "$TMP/win11vm.vmdk" "$UUID" > "$TMP/log" 2>&1 || { cat "$TMP/log"; die "disk ID not set"; }
# permanent names instead of /dev/nvme0n1..., which can change at every start
sed -i "s#\"$P1\"#\"$L/$EFI\"#; s#\"$P3\"#\"$L/$WIN\"#" "$TMP/win11vm.vmdk"
grep -a '^RW' "$TMP/win11vm.vmdk"
size() { cat "/sys/class/block/${1##*/}/size"; }
grep -qa "^RW $(size "$P1") FLAT \"$L/$EFI\" 0" "$TMP/win11vm.vmdk" || die "boot partition is wrong in the disk file"
grep -qa "^RW $(size "$P3") FLAT \"$L/$WIN\" 0" "$TMP/win11vm.vmdk" || die "drive C: is wrong in the disk file"
[ "$(grep -ac 'FLAT "/dev' "$TMP/win11vm.vmdk")" = 2 ] || die "the disk file refers to something else, too"
[ -s "$TMP/win11vm-pt.vmdk" ] || die "copy of the partition table is missing"
install -o "$OLDUSER" -g "$OLDUSER" -m 600 "$TMP/win11vm-pt.vmdk" "$PT" &&
install -o "$OLDUSER" -g "$OLDUSER" -m 600 "$TMP/win11vm.vmdk" "$F" || die "disk file not saved"
echo "ok       new disk file $F"
echo
echo "Done. Log out and in again before the first start."
