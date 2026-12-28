#!/bin/bash
# Physical Media - udev event handler (invoked from the udev rule).
# Usage: pm_event.sh <add|remove|change> <devname>
# Returns immediately; the work is done in the background so udev is not blocked.
source "$(dirname "$0")/pm_common.sh"

ACTION="$1"
DEV="$2"

is_pm_dev "$DEV" || exit 0
enabled || exit 0

(
	sleep 2  # let the kernel settle after the event

	case "$ACTION" in
		remove)
			MP=$(mount_point "$DEV")
			unmount_all_dev "$DEV"
			remove_share "$MP"
			rm -rf "$MP" 2>/dev/null
			plog "Device '/dev/$DEV' removed."
			;;
		add)
			if [ "$(get_cfg AUTOMOUNT)" = "yes" ]; then
				"$(dirname "$0")/pm_mount.sh" "$DEV"
			else
				MP=$(mount_point "$DEV")
				if ! media_present "$DEV"; then
					set_placeholder "$MP" "$PLACEHOLDER_NONE"
				fi
				ensure_share "$DEV" "$MP"
			fi
			plog "Device '/dev/$DEV' added."
			;;
		change)
			# Media changed (disc inserted/ejected/retouched): re-mount cleanly.
			MP=$(mount_point "$DEV")
			unmount_all_dev "$DEV"
			clear_placeholders "$MP"
			if media_present "$DEV"; then
				if [ "$(get_cfg AUTOMOUNT)" = "yes" ] || [ -n "$(grep " ${MP}/\? " /proc/mounts 2>/dev/null)" ]; then
					"$(dirname "$0")/pm_mount.sh" "$DEV"
				else
					set_placeholder "$MP" "$PLACEHOLDER_EMPTY"
					ensure_share "$DEV" "$MP"
				fi
			else
				set_placeholder "$MP" "$PLACEHOLDER_NONE"
				ensure_share "$DEV" "$MP"
			fi
			plog "Media change on '/dev/$DEV'."
			;;
	esac
) >/dev/null 2>&1 &

exit 0
