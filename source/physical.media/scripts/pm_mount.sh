#!/bin/bash
# Physical Media - mount a whole-device medium (optical/floppy).
# Usage: pm_mount.sh <devname>   e.g. 'pm_mount.sh sr0'
source "$(dirname "$0")/pm_common.sh"

DEV="$1"
is_pm_dev "$DEV" || { echo "Error: '$DEV' is not a physical media device." ; exit 1; }
[ -b "/dev/$DEV" ] || { echo "Error: '/dev/$DEV' does not exist." ; exit 1; }

MP=$(mount_point "$DEV")

# Already mounted? Nothing to do.
if [ -n "$(unit_mounts "$MP")" ]; then
	echo "'$DEV' is already mounted at '$MP'."
	ensure_share "$DEV" "$MP"
	exit 0
fi

mkdir -p "$MP"

# No media in the drive: empty share with an 'insert media' placeholder.
if ! media_present "$DEV"; then
	set_placeholder "$MP" "$PLACEHOLDER_NONE"
	ensure_share "$DEV" "$MP"
	plog "No media in '/dev/$DEV'. Share '$MP' shows '$PLACEHOLDER_NONE'."
	echo "No media."
	exit 0
fi

# Multi-partition media: mount each partition as a folder inside the unit share.
PARTS=$(lsblk -nlo NAME,FSTYPE "/dev/$DEV" 2>/dev/null | awk '$2 != "" && $1 != "'"$DEV"'" {print $1}')
if [ -n "$(echo "$PARTS" | tr -d '[:space:]')" ]; then
	COUNT=0
	for part in $PARTS; do
		pfs=$(lsblk -nlo FSTYPE "/dev/$part" 2>/dev/null | head -n 1)
		[ -n "$pfs" ] || continue
		plabel=$(lsblk -nlo LABEL "/dev/$part" 2>/dev/null | head -n 1)
		sub=$(safe_name "${plabel:-Partition $((COUNT + 1))}")
		mkdir -p "$MP/$sub"
		case "$pfs" in
			iso9660|udf) opts="-o ro" ;;
			*) opts="" ;;
		esac
		if mount -t "$pfs" $opts "/dev/$part" "$MP/$sub" 2>/dev/null; then
			COUNT=$((COUNT + 1))
			plog "Mounted '/dev/$part' ($pfs) at '$MP/$sub'."
		else
			plog "Error: cannot mount '/dev/$part' ($pfs)."
		fi
	done
	if [ "$COUNT" -eq 0 ]; then
		set_placeholder "$MP" "$PLACEHOLDER_EMPTY"
	fi
	clear_placeholders "$MP"
	[ "$COUNT" -eq 0 ] && set_placeholder "$MP" "$PLACEHOLDER_EMPTY"
	ensure_share "$DEV" "$MP"
	echo "Mounted $COUNT partition(s)."
	exit 0
fi

# Single filesystem on the whole device.
FS=$(blkid -o value -s TYPE "/dev/$DEV" 2>/dev/null | head -n 1)
[ -n "$FS" ] || FS=$(lsblk -nlo FSTYPE "/dev/$DEV" 2>/dev/null | grep -v '^$' | head -n 1)

# Media present but no usable file system (blank/format-free disc, blank floppy).
if [ -z "$FS" ]; then
	set_placeholder "$MP" "$PLACEHOLDER_EMPTY"
	ensure_share "$DEV" "$MP"
	plog "'/dev/$DEV' has media but no recognizable file system. Share shows '$PLACEHOLDER_EMPTY'."
	echo "Empty media."
	exit 0
fi

clear_placeholders "$MP"

case "$FS" in
	iso9660|udf|udf_filesystem) OPTS="-o ro" ; RW="0" ;;
	vfat|fat|fat32|exfat|ntfs|hfs+|ext2|ext3|ext4|btrfs|xfs) OPTS="" ; RW="1" ;;
	*) OPTS="-o ro" ; RW="0" ;;
esac

if mount -t "$FS" $OPTS "/dev/$DEV" "$MP" 2>/dev/null; then
	plog "Mounted '/dev/$DEV' ($FS) at '$MP'."
	# Read-only medium with no files: show the empty-media placeholder.
	if [ "$RW" = "0" ] && [ -z "$(ls -A "$MP" 2>/dev/null)" ]; then
		set_placeholder "$MP" "$PLACEHOLDER_EMPTY"
	fi
	ensure_share "$DEV" "$MP"
	echo "Mounted."
else
	set_placeholder "$MP" "$PLACEHOLDER_EMPTY"
	ensure_share "$DEV" "$MP"
	plog "Error: cannot mount '/dev/$DEV' ($FS)."
	echo "Mount failed."
	exit 1
fi
