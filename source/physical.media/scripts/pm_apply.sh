#!/bin/bash
# Physical Media - WebUI action handler (called via update.php #command).
# Usage:
#   pm_apply.sh apply                        (config saved by update.php; sync state)
#   pm_apply.sh scan
#   pm_apply.sh mount <dev>
#   pm_apply.sh umount <dev>
#   pm_apply.sh eject <dev>
#   pm_apply.sh rename <dev> <new name>      (empty new name = reset)
source "$(dirname "$0")/pm_common.sh"

ACTION="$1"
DEV="$2"
NEW="$3"

rename_unit() {
	dev="$1"
	old_mp="$2"
	# Move any current mounts to the new mount point. Names may contain
	# spaces, so read the mountpoints line by line and unmount deepest
	# first - a bare for/$( ) split "TR00 BACON king" into three lonely
	# words, umounted none of them, and let the ghost mount keep the old
	# folder alive on every second rename.
	mounted=""; subdirs=""
	while IFS= read -r m; do
		[ -n "$m" ] || continue
		mounted="yes"
		rel=${m#"$old_mp"}
		subdirs="$subdirs $rel"
		umount "$m" 2>/dev/null || umount -l "$m" 2>/dev/null
	done < <(unit_mounts "$old_mp" | sort -r)
	# A busy disc can linger for a moment; one lazy retry before the old
	# folder is deleted, so the live-mount veto cannot strand it.
	if [ -n "$mounted" ] && [ -n "$(unit_mounts "$old_mp")" ]; then
		sleep 1
		while IFS= read -r m; do
			[ -n "$m" ] || continue
			umount -l "$m" 2>/dev/null
		done < <(unit_mounts "$old_mp")
	fi
	remove_share "$old_mp"
	# Remove the folder too: placeholder files make a plain rmdir fail, which
	# is what left the old share folders (and their shares) behind forever.
	if [ -d "$old_mp" ] && [ -z "$(unit_mounts "$old_mp")" ]; then
		# rmdir never worked here: the folder always still carries our hidden
		# marker, so the old name survived every rename. Drop the marker and
		# the placeholders, then take the folder out for real.
		rm -f "$old_mp/.physical-media" "$old_mp/$PLACEHOLDER_NONE" "$old_mp/$PLACEHOLDER_EMPTY" 2>/dev/null
		rm -rf "$old_mp" 2>/dev/null
		plog "rename: removed old unit folder '$old_mp'."
	fi
	if enabled; then
		if [ -n "$mounted" ]; then
			"$(dirname "$0")/pm_mount.sh" "$dev"
		else
			new_mp=$(mount_point "$dev")
			mkdir -p "$new_mp"
			if ! media_present "$dev"; then
				set_placeholder "$new_mp" "$PLACEHOLDER_NONE"
			fi
			ensure_share "$dev" "$new_mp"
		fi
	fi
}

case "$ACTION" in
	apply)
		plog "apply: ENABLED=$(get_cfg ENABLED) AUTOMOUNT=$(get_cfg AUTOMOUNT) SHARE=$(get_cfg SHARE)"
		cleanup_stale_shares
		if ! is_pm_dev "$DEV"; then
			# Global settings applied.
			if enabled; then
				"$(dirname "$0")/rc.physicalmedia" start
			else
				"$(dirname "$0")/rc.physicalmedia" stop
			fi
		fi
		;;
	scan)
		"$(dirname "$0")/rc.physicalmedia" restart
		;;
	mount)
		is_pm_dev "$DEV" && "$(dirname "$0")/pm_mount.sh" "$DEV"
		;;
	umount)
		is_pm_dev "$DEV" && "$(dirname "$0")/pm_unmount.sh" "$DEV"
		;;
	eject)
		is_pm_dev "$DEV" && "$(dirname "$0")/pm_eject.sh" "$DEV"
		;;
	rename)
		is_pm_dev "$DEV" || exit 1
		san=$(echo "$NEW" | tr -dc 'A-Za-z0-9._ -' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
		# Capture the OLD mount point before the custom name changes, so the
		# old SMB share is the one that actually gets removed.
		old_mp=$(mount_point "$DEV")
		set_custom_name "$DEV" "$san"
		rename_unit "$DEV" "$old_mp"
		cleanup_stale_shares
		plog "Unit '$DEV' renamed to '$(unit_name "$DEV")'."
		;;
	*)
		echo "usage: pm_apply.sh apply|scan|mount|umount|eject|rename [dev] [name]"
		exit 1
		;;
esac
