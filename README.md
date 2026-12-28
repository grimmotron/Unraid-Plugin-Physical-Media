<img src="source/physical.media/images/Unraid-Plugin-Physical-Media-icon.png" alt="Physical Media" width="128" align="left" hspace="16">

# Physical Media — Unraid Plugin

Detects optical drives (CD/DVD/BD), floppy drives and similar whole-device media
and mounts/shares them just like **Unassigned Devices** does for HDDs/SSDs.

Built for archival work: swap a disc, and the network folder updates itself.

*By **GRIMMOTRON***

## Requirements

- Unraid OS 6.12+
- **Unassigned Devices** must be installed (used for the SMB share mechanism,
  same approach as UD Plus / Preclear). Tape/LTO is deliberately not handled —
  it deserves its own plugin.

## Features

- **Accessible from the Plugins page**: clicking the plugin's icon opens the
  Physical Media page — a unit list with Mount / Unmount / Eject and a
  **Scan / Rescan** button. No menu entries are added to Main or Settings.
- **Enable toggle at the top** of the page, **default: OFF**.
  While off, the plugin does nothing at all.
- **Naming**: `Optical Drive - <Vendor> <Model>` / `Floppy Drive - <Vendor> <Model>`,
  falling back to `Optical Drive 1`, `Floppy Drive 2`, … Rename and Reset-name
  buttons on the settings page.
- **Media states** (shown in the share folder):
  - Drive present, no disc/floppy → folder shows `[EMPTY - INSERT MEDIA]`
  - Disc/floppy inserted but blank or no files → `[EMPTY MEDIA]`
  - Multi-partition media → each partition appears as its own folder inside the
    unit share.
- **Hotplug & media-change aware**: udev rules on `sr*`/`fd*` re-probe and
  re-mount automatically when you swap discs — no WebUI interaction needed.
- **SMB exposure** via Unassigned Devices' own share mechanism, so units behave
  exactly like UD device shares in Windows Explorer.

## Build

```powershell
pwsh -File build.ps1    # regenerates physical.media.plg from source/
```

## Install (manual, for testing)

1. Run `build.ps1` to produce `physical.media.plg`.
2. On your Unraid server: **Plugins → Install Plugin** and point it at the file
   (copy the `.plg` to `/boot/extra/` and install from there), or install via URL
   once hosted.
3. The plugin installs **disabled**. Click the plugin's icon on the Plugins page,
   flip the switch on, and press **Scan / Rescan**.

## Uninstall

Remove via the Plugins page: unmounts everything, removes Samba shares, the udev
rules, and plugin files. Settings are kept in `/boot/config/plugins/physical.media/`.

## Layout

```
source/physical.media/
├── PhysicalMedia.page          # Main-page section
├── PhysicalMediaSettings.page  # Settings page (enable toggle, rename)
├── default.cfg                 # ENABLED="no" by default
├── include/physicalmedia.css
├── event/started, stopping_svcs # emhttp start/shutdown hooks
└── scripts/
    ├── pm_common.sh            # names, paths, placeholders, SMB helpers
    ├── pm_scan.sh              # device list (sr*, fd*)
    ├── pm_mount.sh             # whole-device mount + media states
    ├── pm_unmount.sh, pm_eject.sh
    ├── pm_event.sh             # udev handler (add/remove/change)
    ├── pm_apply.sh             # WebUI action dispatcher (incl. rename/reset)
    └── rc.physicalmedia        # start/stop: udev rules + initial scan
```

## Safety notes

- Never touches array disks or UD-managed devices; only `/dev/sr*` and `/dev/fd*`.
- Optical media mounts read-only; no format/partition tools exist in this plugin.
- Disabled by default; uninstall or reboot leaves a clean state (Unraid runs from RAM).
