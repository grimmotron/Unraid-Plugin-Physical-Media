#!/bin/bash
# Physical Media - unmount a unit. Share remains, folder shows empty.
# Usage: pm_unmount.sh <devname>
source "$(dirname "$0")/pm_common.sh"

DEV="$1"
is_pm_dev "$DEV" || { echo "Error: '$DEV' is not a physical media device." ; exit 1; }

MP=$(mount_point "$DEV")
if [ -z "$(unit_mounts "$MP")" ]; then
	echo "'$DEV' is not mounted."
	exit 0
fi

unmount_all_dev "$DEV"
if [ -n "$(unit_mounts "$MP")" ]; then
	plog "Error: '/dev/$DEV' could not be fully unmounted (busy?)."
	echo "Unmount failed (device busy?)."
	exit 1
fi

plog "Unmounted '/dev/$DEV' from '$MP'."
# If the drive still holds no media, fall back to the 'insert media' placeholder.
if ! media_present "$DEV"; then
	set_placeholder "$MP" "$PLACEHOLDER_NONE"
fi
ensure_share "$DEV" "$MP"
echo "Unmounted."
