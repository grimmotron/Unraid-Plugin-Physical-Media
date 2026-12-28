#!/bin/bash
# Physical Media - eject optical media.
# Usage: pm_eject.sh <devname>
source "$(dirname "$0")/pm_common.sh"

DEV="$1"
case "$DEV" in sr[0-9]*) : ;; *) echo "Error: eject only works on optical drives." ; exit 1 ;; esac
[ -b "/dev/$DEV" ] || { echo "Error: '/dev/$DEV' does not exist." ; exit 1; }

MP=$(mount_point "$DEV")
unmount_all_dev "$DEV"

if command -v eject >/dev/null 2>&1; then
	eject "/dev/$DEV" 2>/dev/null || eject -X "/dev/$DEV" 2>/dev/null
else
	hdparm -e "/dev/$DEV" 2>/dev/null
fi

if ! media_present "$DEV"; then
	set_placeholder "$MP" "$PLACEHOLDER_NONE"
fi
plog "Ejected media from '/dev/$DEV'."
echo "Ejected."
