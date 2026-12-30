#!/bin/bash
# Physical Media - common functions and paths.

PLG_NAME="physical.media"
PLG_DIR="/usr/local/emhttp/plugins/${PLG_NAME}"
CFG_DIR="/boot/config/plugins/${PLG_NAME}"
CFG_FILE="${CFG_DIR}/${PLG_NAME}.cfg"
DEV_DIR="${CFG_DIR}/devices"
STATE_DIR="/var/state/${PLG_NAME}"
MNT_ROOT="/mnt/disks"
LOG_TAG="physical-media"
# Stamped by build.ps1 at build time, so every log line and the plugin page
# prove which build the server is actually running.
PM_VERSION="__PM_VERSION__"
PLACEHOLDER_NONE="[EMPTY - INSERT MEDIA]"
PLACEHOLDER_EMPTY="[EMPTY MEDIA]"

plog() { logger -t "$LOG_TAG" -- "$1" 2>/dev/null; }

get_cfg() {
	local v=""
	if [ -f "$CFG_FILE" ]; then
		v=$(sed -n "s/^${1}=\"\{0,1\}\([^\"]*\)\"\{0,1\}$/\1/p" "$CFG_FILE" | head -n 1)
	fi
	echo "$v"
}

enabled() { [ "$(get_cfg ENABLED)" = "yes" ]; }

is_pm_dev() {
	case "$1" in
		sr[0-9]*|fd[0-9]*) return 0 ;;
		*) return 1 ;;
	esac
}

media_present() {
	local sz
	[ -b "/dev/$1" ] || return 1
	sz=$(blockdev --getsize64 "/dev/$1" 2>/dev/null)
	[ "${sz:-0}" -gt 1024 ]
}

sys_attr() {
	local a="/sys/block/$1/device/$2"
	if [ -f "$a" ]; then
		tr -d '\0' < "$a" | sed 's/[[:space:]]*$//'
	fi
}

unit_type() {
	case "$1" in
		sr*) echo "optical" ;;
		fd*) echo "floppy" ;;
		*) echo "unknown" ;;
	esac
}

# Default unit name: "<Type>-Drive_<Vendor>-<Model>", or "<Type>-Drive_<N>"
# when the device exposes no vendor/model information. Spaces are replaced
# with dashes (underscore between the type and the rest) so unit names, and
# therefore share names and mount paths, never contain spaces: /proc/mounts
# escapes spaces as \040 and SMB paths stay much easier to handle without.
# Example: "Optical-Drive_hp-DVDROM-DH20N".
default_name() {
	local dev="$1" base v m prefix idx=0 pos=0 d
	case "$(unit_type "$dev")" in
		optical) base="Optical-Drive" ;;
		*) base="Floppy-Drive" ;;
	esac
	v=$(sys_attr "$dev" vendor)
	m=$(sys_attr "$dev" model)
	v=$(echo "$v" | tr -dc 'A-Za-z0-9._ -' | tr ' ' '-' | sed 's/[[:space:]]*$//')
	m=$(echo "$m" | tr -dc 'A-Za-z0-9._ -' | tr ' ' '-' | sed 's/[[:space:]]*$//')
	if [ -n "$m" ]; then
		if [ -n "$v" ]; then
			echo "${base}_${v}-${m}"
		else
			echo "${base}_${m}"
		fi
		return
	fi
	prefix=$(echo "$dev" | sed 's/[0-9]*$//')
	for d in $(ls /sys/block 2>/dev/null | grep "^${prefix}"); do
		pos=$((pos + 1))
		[ "$d" = "$dev" ] && idx=$pos
	done
	[ "$idx" -gt 0 ] || idx=1
	echo "${base}_${idx}"
}

custom_name() {
	local f="${DEV_DIR}/${1}.cfg" n=""
	if [ -f "$f" ]; then
		n=$(sed -n 's/^NAME="\{0,1\}\([^"]*\)"\{0,1\}$/\1/p' "$f" | head -n 1)
		n=$(echo "$n" | sed 's/[[:space:]]*$//')
		n=$(name_clean "$n")
	fi
	echo "$n"
}

set_custom_name() {
	mkdir -p "$DEV_DIR"
	if [ -z "$2" ]; then
		rm -f "${DEV_DIR}/${1}.cfg"
	else
		echo "NAME=\"$2\"" > "${DEV_DIR}/${1}.cfg"
	fi
}

unit_name() {
	local c
	c=$(custom_name "$1")
	if [ -n "$c" ]; then
		echo "$c"
	else
		default_name "$1"
	fi
}

# Sanitise a name the same way vendor/model strings are sanitised in
# default_name(): drop everything outside A-Za-z0-9._-, turn every space into
# a dash, collapse runs of dashes and trim them from the ends, so mount paths,
# volume folders and share names never contain spaces.
name_clean() {
	echo "$1" | tr -dc 'A-Za-z0-9._ -' | tr ' ' '-' | sed 's/-\{2,\}/-/g;s/^-//;s/-$//'
}

safe_name() {
	local n
	n=$(name_clean "$1")
	[ -n "$n" ] || n="$1"
	echo "$n"
}

# /proc/mounts escapes spaces as \040, so unit names containing spaces must be
# unescaped before they can be compared against mount points.
mount_point() {
	local mp
	mp="${MNT_ROOT}/$(safe_name "$(unit_name "$1")")"
	if awk -v m="$mp" -v d="/dev/$1" '{p=$2; gsub(/\\040/, " ", p)} p == m && $1 != d {f=1} END{exit !f}' /proc/mounts 2>/dev/null; then
		mp="${mp} ($1)"
	fi
	echo "$mp"
}

# Enumerate Physical Media devices (optical + floppy).
list_pm_devs() {
	ls /sys/block 2>/dev/null | grep -E '^(sr|fd)[0-9]+$' | sort
}

# Current mountpoints in /proc/mounts for a device, as real (unescaped) paths.
device_mounts() {
	awk -v d="/dev/$1" '$1 == d {p=$2; gsub(/\\040/, " ", p); print p}' /proc/mounts
}

# Mountpoints under a unit's root directory (our whole-device mounts).
# Prints real (unescaped) paths so callers can pass them to umount/find.
unit_mounts() {
	local mp="$1"
	awk -v m="$mp" '{p=$2; gsub(/\\040/, " ", p)} index(p, m) == 1 {print p}' /proc/mounts
}

clear_placeholders() {
	local mp="$1"
	[ -d "$mp" ] || return 0
	rm -f "$mp/$PLACEHOLDER_NONE" "$mp/$PLACEHOLDER_EMPTY" 2>/dev/null
}

set_placeholder() {
	local mp="$1" txt="$2"
	mkdir -p "$mp"
	rm -f "$mp/$PLACEHOLDER_NONE" "$mp/$PLACEHOLDER_EMPTY" 2>/dev/null
	touch "$mp/$txt" 2>/dev/null
}

# SMB exposure through Unassigned Devices' own mechanism (UD is a dependency).
smb_add() {
	[ -f /usr/local/emhttp/plugins/unassigned.devices/include/lib.php ] || return 1
	php -r '
		chdir("/usr/local/emhttp");
		require("plugins/unassigned.devices/include/lib.php");
		add_smb_share($argv[1], $argv[2] === "1", $argv[3] === "1");
	' "$1" "$2" "$3" 2>/dev/null
}

smb_rm() {
	[ -f /usr/local/emhttp/plugins/unassigned.devices/include/lib.php ] || return 1
	php -r '
		chdir("/usr/local/emhttp");
		require("plugins/unassigned.devices/include/lib.php");
		rm_smb_share($argv[1]);
	' "$1" 2>/dev/null
}

# Ensure a Samba share exists for a unit root (even when no media is inserted).
# Usage: ensure_share <devname> <mountpoint>
ensure_share() {
	local mp="$2" rw="0" fat="0" opts
	mkdir -p "$mp"
	# Hidden marker proving this folder is ours, so cleanup_stale_shares can
	# reclaim it without ever guessing about Unassigned Devices' folders.
	touch "$mp/.physical-media" 2>/dev/null
	# Own the unit root as nobody:nogroup (65534), the same owner Unassigned
	# Devices shares show in the file explorer, so ours stop standing out.
	chown 65534:65534 "$mp" 2>/dev/null
	if ! enabled || [ "$(get_cfg SHARE)" != "yes" ]; then
		return 0
	fi
	opts=$(awk -v m="$mp" '{p=$2; gsub(/\\040/, " ", p)} index(p, m) == 1 {print $4; exit}' /proc/mounts)
	case "$opts" in
		*ro*) rw="0" ;;
		"") rw="1" ;;
		*) rw="1" ;;
	esac
	fat="0"
	smb_add "$mp" "$rw" "$fat"
}

remove_share() {
	smb_rm "$1"
}

# Clean up stale Physical Media unit folders and share configs.
#
# Design rule (learned the hard way): a folder under /mnt/disks is removed
# only when ALL of the following hold. Every check is independent, so a single
# broken assumption can never delete a disk that is still in use:
#   1. It is not the current mount point of a Physical Media unit.
#   2. Nothing foreign is mounted under it right now. A live mount by an
#      Unassigned Devices disk or any device that is not one of ours (sr/fd)
#      means the folder is in use - stale or not, it stays. A mount of our
#      own device whose current root lives elsewhere is a ghost left by the
#      old rename bug: it does NOT veto, the reclaim step below releases it.
#   3. No Unassigned Devices share config points at it.
#   4. No Unassigned Devices config file mentions it.
#   5. It is provably ours: a .physical-media marker, one of our placeholder
#      files, a unit-name pattern (Optical-Drive_* / Floppy-Drive_*), or a
#      live mount by one of our own devices (a ghost left by an old rename).
# Every keep-or-remove decision is logged to the syslog (tag physical-media).
cleanup_stale_shares() {
	local f d cur ours
	plog "cleanup: start (physical.media $PM_VERSION)."
	for f in /etc/samba/unassigned-shares/*.conf; do
		[ -f "$f" ] || continue
		d=$(sed -n 's/^[[:space:]]*path[[:space:]]*=[[:space:]]*//p' "$f" | head -n 1)
		d=$(echo "$d" | sed 's/[[:space:]]*$//')
		case "$d" in /mnt/disks/*) ;; *) continue ;; esac
		[ -d "$d" ] && continue
		smb_rm "$d"
		plog "Removed stale SMB share '$d'."
	done
	if [ -f /boot/config/smb-extra.conf ]; then
		php -r '
			$f = "/boot/config/smb-extra.conf";
			$s = file_get_contents($f);
			if ($s === false) exit;
			$n = 0;
			$out = preg_replace_callback("/^\[[^\]]+\][^\[]*/ms", function($m) use (&$n) {
				if (preg_match("/path\s*=\s*(.+)$/im", $m[0], $p) && !is_dir(trim($p[1]))) { $n++; return ""; }
				return $m[0];
			}, $s);
			if ($n > 0) { file_put_contents($f, $out); exec("/etc/rc.d/rc.samba restart"); }
		' 2>/dev/null
	fi
	for d in /mnt/disks/*/; do
		d=${d%/}
		[ -d "$d" ] || continue
		# 1) Current unit root: the unit loop recreates its share config right
		# after this runs, so removing it here only unmounts for no reason.
		for cur in $(list_pm_devs); do
			[ "$d" = "$(mount_point "$cur")" ] && continue 2
		done
		# 2) Hard veto: a live mount at or under this folder by a device that is
		# not ours (Unassigned Devices disks, manual mounts). Mounts of our own
		# sr/fd devices whose current root is elsewhere are ghosts and must not
		# veto - the reclaim step below releases them.
		if awk -v m="$d" '{p=$2; gsub(/\\040/, " ", p)} (p == m || index(p, m "/") == 1) && $1 !~ /^\/dev\/(sr|fd)/ {found=1; exit} END{exit !found}' /proc/mounts 2>/dev/null; then
			plog "cleanup: kept '$d' (live mount under it by a foreign device)."
			continue
		fi
		# 3) An Unassigned Devices share config references it.
		for f in /etc/samba/unassigned-shares/*.conf; do
			[ -f "$f" ] || continue
			if [ "$(sed -n 's/^[[:space:]]*path[[:space:]]*=[[:space:]]*//p' "$f" | head -n 1 | sed 's/[[:space:]]*$//')" = "$d" ]; then
				plog "cleanup: kept '$d' (an Unassigned Devices share config points at it)."
				continue 2
			fi
		done
		# 4) An Unassigned Devices config file mentions it.
		if grep -rqs -- "$d" /boot/config/unassigned.devices /boot/config/unassigned.devices.cfg 2>/dev/null; then
			plog "cleanup: kept '$d' (an Unassigned Devices config mentions it)."
			continue
		fi
		# 5) Proof of ownership.
		ours=""
		[ -e "$d/.physical-media" ] && ours="marker file"
		{ [ -e "$d/$PLACEHOLDER_NONE" ] || [ -e "$d/$PLACEHOLDER_EMPTY" ]; } && [ -z "$ours" ] && ours="placeholder file"
		case "${d##*/}" in
			Optical-Drive_*|Floppy-Drive_*) [ -z "$ours" ] && ours="unit-name pattern" ;;
		esac
		# Custom-named ghosts carry no marker and no placeholder, but a live
		# mount by one of our own devices proves the folder is ours.
		if [ -z "$ours" ] && awk -v m="$d" '{p=$2; gsub(/\\040/, " ", p)} (p == m || index(p, m "/") == 1) && $1 ~ /^\/dev\/(sr|fd)/ {found=1; exit} END{exit !found}' /proc/mounts 2>/dev/null; then
			ours="live mount by one of our devices"
		fi
		if [ -z "$ours" ]; then
			plog "cleanup: kept '$d' (not ours)."
			continue
		fi
		# Ours and inert: reclaim it.
		while read -r m; do
			umount "$m" 2>/dev/null || umount -l "$m" 2>/dev/null
		done < <(unit_mounts "$d")
		smb_rm "$d"
		rm -rf "$d" 2>/dev/null
		plog "Removed stale unit folder '$d' (ours: $ours, ghost mounts released)."
	done
}

unmount_all_dev() {
	local mp root
	root=$(mount_point "$1")
	# Read mountpoints line by line and unmount deepest first: unit names may
	# contain spaces (a bare for/$( ) would split them into pieces and never
	# umount anything), and a parent mount stays busy while a child is mounted.
	while IFS= read -r mp; do
		[ -n "$mp" ] || continue
		umount "$mp" 2>/dev/null || umount -l "$mp" 2>/dev/null
	done < <(device_mounts "$1" | sort -r)
	# Everything under the unit root (volume folders, partition mounts).
	while IFS= read -r mp; do
		[ -n "$mp" ] || continue
		umount "$mp" 2>/dev/null || umount -l "$mp" 2>/dev/null
	done < <(unit_mounts "$root" | sort -r)
	# Drop volume folders left empty by an unmount or ejected disc.
	[ -d "$root" ] && find "$root" -mindepth 1 -maxdepth 1 -type d -empty -delete 2>/dev/null
}
