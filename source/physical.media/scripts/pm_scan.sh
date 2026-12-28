#!/bin/bash
# Physical Media - device scan.
# Usage: pm_scan.sh list   -> one line per unit: dev|type|name|media|fstype|mountpoint|mounted
source "$(dirname "$0")/pm_common.sh"

ACTION="${1:-list}"

case "$ACTION" in
	list)
		for dev in $(list_pm_devs); do
			mp=$(mount_point "$dev")
			if media_present "$dev"; then media="yes"; else media="no"; fi
			fs=$(blkid -o value -s TYPE "/dev/$dev" 2>/dev/null | head -n 1)
			[ -n "$fs" ] || fs=$(lsblk -nlo FSTYPE "/dev/$dev" 2>/dev/null | grep -v '^$' | head -n 1)
			mounted="no"
			mp2=$(unit_mounts "$mp" | head -n 1)
			[ -n "$mp2" ] && mounted="yes"
			echo "${dev}|$(unit_type "$dev")|$(unit_name "$dev")|${media}|${fs}|${mp}|${mounted}"
		done
		;;
	*)
		echo "usage: pm_scan.sh list"
		exit 1
		;;
esac
