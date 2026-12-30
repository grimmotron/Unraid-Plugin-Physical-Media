# Builds physical.media.plg from the source/ tree.
# Usage: pwsh -File build.ps1
$ErrorActionPreference = 'Stop'
$root = if ($PSScriptRoot) { $PSScriptRoot } else { 'U:\Dev\Unraid-Plugin-Physical-Media\Unraid-Plugin-Physical-Media' }
$src  = Join-Path $root 'source\physical.media'
$out  = Join-Path $root 'physical.media.plg'

# Version: yyyy.MM.dd.NNNN. The 4-digit suffix counts builds per day so
# Unraid's update check always sees a newer version string (re-using the same
# date-only string made it believe no update was available). The last issued
# number is recorded in build_version.txt - commit it together with the .plg
# so the sequence stays intact across clones. As a safety net we also read the
# .plg already published on GitHub and never reuse a number that is out there.
$today       = Get-Date -Format 'yyyy.MM.dd'
$counterFile = Join-Path $root 'build_version.txt'
$buildNum    = 0
if (Test-Path $counterFile) {
    $last = (Get-Content -Raw -Path $counterFile).Trim()
    if ($last -match '^(\d{4}\.\d{2}\.\d{2})\.(\d{4})$' -and $Matches[1] -eq $today) {
        $buildNum = [int]$Matches[2] + 1
    }
}
try {
    $rawUrl    = 'https://raw.githubusercontent.com/grimmotron/Unraid-Plugin-Physical-Media/main/physical.media.plg'
    $remoteTxt = (Invoke-WebRequest -UseBasicParsing -TimeoutSec 10 -Uri $rawUrl).Content
    if ($remoteTxt -match '<!ENTITY\s+version\s+"(\d{4}\.\d{2}\.\d{2})\.(\d{4})"') {
        if ($Matches[1] -eq $today -and [int]$Matches[2] -ge $buildNum) {
            $buildNum = [int]$Matches[2] + 1
        }
    }
} catch { }
$version = '{0}.{1:d4}' -f $today, $buildNum
Set-Content -Path $counterFile -Value $version -Encoding ascii

# Icon: whatever PNG sits in images/ (only the file name goes in the .plg).
$pngFile = Get-ChildItem -Path (Join-Path $src 'images') -Filter '*.png' | Select-Object -First 1
if (-not $pngFile) { throw "No .png icon found under $src\images" }

function XmlEscape([string]$s) {
    ($s -replace '&', '&amp;') -replace '<', '&lt;' -replace '>', '&gt;'
}

$sb = [System.Text.StringBuilder]::new()

[void]$sb.AppendLine("<?xml version='1.0' standalone='yes'?>")
[void]$sb.AppendLine('<!DOCTYPE PLUGIN [')
[void]$sb.AppendLine("<!ENTITY name      `"physical.media`">")
[void]$sb.AppendLine('<!ENTITY author    "&lt;b&gt;GRIMMOTRON&lt;/b&gt;">')
[void]$sb.AppendLine("<!ENTITY version   `"$version`">")
[void]$sb.AppendLine('<!ENTITY launch    "Main/PhysicalMedia">')
[void]$sb.AppendLine('<!ENTITY gitURL    "https://raw.githubusercontent.com/grimmotron/Unraid-Plugin-Physical-Media/main">')
[void]$sb.AppendLine('<!ENTITY pluginURL "&gitURL;/&name;.plg">')
[void]$sb.AppendLine('<!ENTITY supportURL "https://github.com/grimmotron/Unraid-Plugin-Physical-Media">')
[void]$sb.AppendLine(']>')
[void]$sb.AppendLine("<PLUGIN name=`"&name;`" author=`"&author;`" version=`"&version;`" launch=`"&launch;`" pluginURL=`"&pluginURL;`" support=`"&supportURL;`" icon=`"$($pngFile.Name)`" min=`"6.12.0`">")
[void]$sb.AppendLine('')
[void]$sb.AppendLine('<CHANGES>')
[void]$sb.AppendLine('###&name;')
[void]$sb.AppendLine('###&version;')
[void]$sb.AppendLine('- 2026.12.30.0002 - The plugin page now registers exactly like Unassigned Devices'' page does: its settings appear only on its own page (opened by clicking the plugin), and nothing leaks into the Main tab anymore. Cleanup also logs every folder decision to the syslog (tag physical-media), so any future stray unmount can be traced to an exact line.')
[void]$sb.AppendLine('- 2026.12.30 - Unassigned Devices disks are safe: cleanup only reclaims folders that are provably ours (marked, placeholder-bearing, or holding optical/floppy mounts); anything with a hard-drive mount under it is never touched.')
[void]$sb.AppendLine('- 2026.12.29 - Space-free unit names (e.g. Optical-Drive_hp-DVDROM-DH20N); discs mount into a volume-named folder inside the share; leftover folders from renames are reclaimed.')
[void]$sb.AppendLine('- 2026.12.28 - Fixed mount/unmount buttons, toggles, settings save and the devices grid; slow discs no longer stall mounting.')
[void]$sb.AppendLine('- Icon fix: the icon is now delivered by the install script (the old post-install block was silently skipped by Unraid) and restored from a flash cache at every boot.')
[void]$sb.AppendLine('- Initial release: optical and floppy drive detection, mounting, SMB sharing (via Unassigned Devices), Main-page section, enable toggle (default OFF).')
[void]$sb.AppendLine('')
[void]$sb.AppendLine('Meanwhile, in the hardware hall of fame: the floppy disk, 1.44 MB of pure optimism on a platter that doubles as a dust magnet; and the optical disc, spinning at full speed in a sealed tray, pretending not to hear you call it "media".')
[void]$sb.AppendLine('Respect both. One of them will still read your 1998 tax return, and the other one holds the entire family photo archive at 1.44 MB per file.')
[void]$sb.AppendLine('Meanwhile, the plugin itself has learned manners: its settings no longer wander into the Main tab uninvited (unlike optical discs, which wander into every tray in the house), and Unassigned Devices'' disks now sit behind velvet ropes - looked at, never touched. The floppy, for its part, remains the only storage medium ever to hold 1.44 MB and one very big dream.')
[void]$sb.AppendLine('</CHANGES>')
[void]$sb.AppendLine('')

# Pre-install: require Unassigned Devices.
[void]$sb.AppendLine('<FILE Run="/bin/bash" Method="pre-install">')
[void]$sb.AppendLine('<INLINE>')
[void]$sb.AppendLine('if [ ! -f /boot/config/plugins/unassigned.devices.plg ] &amp;&amp; [ ! -d /usr/local/emhttp/plugins/unassigned.devices ]; then')
[void]$sb.AppendLine('echo "Physical Media requires the Unassigned Devices plugin. Install Unassigned Devices first."')
[void]$sb.AppendLine('exit 1')
[void]$sb.AppendLine('fi')
[void]$sb.AppendLine('</INLINE>')
[void]$sb.AppendLine('</FILE>')
[void]$sb.AppendLine('')

# Install every source file as an inline FILE entry (the icon PNG is handled below).
Get-ChildItem -Path $src -Recurse -File | Where-Object { $_.Extension -ne '.png' } | ForEach-Object {
    $rel = $_.FullName.Substring($src.Length + 1) -replace '\\', '/'
    $dest = "/usr/local/emhttp/plugins/physical.media/$rel"
    $mode = if ($rel -like 'scripts/*' -or $rel -like 'event/*') { '0775' } else { '0644' }
    $content = Get-Content -Raw -Path $_.FullName
    $content = $content -replace "`r`n", "`n"
    [void]$sb.AppendLine("<FILE Name=`"$dest`" Mode=`"$mode`">")
    [void]$sb.AppendLine('<INLINE>')
    [void]$sb.AppendLine((XmlEscape $content))
    [void]$sb.AppendLine('</INLINE>')
    [void]$sb.AppendLine('</FILE>')
    [void]$sb.AppendLine('')
}

# Install script: plain FILE block (no Method attribute). Unraid's installer
# only honours the documented Method values (none/install/remove/update) and
# silently skips anything else - that is why the old Method="post-install"
# icon step never ran. FILE blocks execute in document order. The icon is
# decoded from the embedded base64, a copy is cached on flash, and
# rc.physicalmedia restores it from that cache at every boot.
$iconB64  = [Convert]::ToBase64String([System.IO.File]::ReadAllBytes($pngFile.FullName)) -replace '(.{76})', "`$1`n"
[void]$sb.AppendLine('<FILE Run="/bin/bash">')
[void]$sb.AppendLine('<INLINE>')
[void]$sb.AppendLine('mkdir -p /boot/config/plugins/physical.media/devices /var/state/physical.media /boot/config/plugins/physical.media/images /usr/local/emhttp/plugins/physical.media/images')
[void]$sb.AppendLine((XmlEscape "base64 -d > /usr/local/emhttp/plugins/physical.media/images/$($pngFile.Name) <<'PMICON_EOF'"))
[void]$sb.AppendLine($iconB64)
[void]$sb.AppendLine('PMICON_EOF')
$iconCheck = 'ls -l /usr/local/emhttp/plugins/physical.media/images/ && head -c 8 /usr/local/emhttp/plugins/physical.media/images/' + $pngFile.Name + ' | od -An -tx1'
[void]$sb.AppendLine((XmlEscape $iconCheck))
[void]$sb.AppendLine('cp -f /usr/local/emhttp/plugins/physical.media/images/' + $pngFile.Name + ' /boot/config/plugins/physical.media/images/')
[void]$sb.AppendLine('if [ ! -f /boot/config/plugins/physical.media/physical.media.cfg ]; then')
[void]$sb.AppendLine('cp /usr/local/emhttp/plugins/physical.media/default.cfg /boot/config/plugins/physical.media/physical.media.cfg')
[void]$sb.AppendLine('fi')
[void]$sb.AppendLine('/usr/local/emhttp/plugins/physical.media/scripts/rc.physicalmedia start')
[void]$sb.AppendLine('echo ""')
[void]$sb.AppendLine('echo "Physical Media installed. Click the plugin icon on the Plugins page to enable it."')
[void]$sb.AppendLine('</INLINE>')
[void]$sb.AppendLine('</FILE>')
[void]$sb.AppendLine('')

# Remove: clean everything up.
[void]$sb.AppendLine('<FILE Run="/bin/bash" Method="remove">')
[void]$sb.AppendLine('<INLINE>')
[void]$sb.AppendLine('/usr/local/emhttp/plugins/physical.media/scripts/rc.physicalmedia stop 2&gt;/dev/null')
[void]$sb.AppendLine('rm -f /etc/udev/rules.d/99-physical-media.rules')
[void]$sb.AppendLine('udevadm control --reload 2&gt;/dev/null')
[void]$sb.AppendLine('rm -rf /usr/local/emhttp/plugins/physical.media /var/state/physical.media')
[void]$sb.AppendLine('echo "Physical Media has been uninstalled. Settings kept in /boot/config/plugins/physical.media."')
[void]$sb.AppendLine('</INLINE>')
[void]$sb.AppendLine('</FILE>')
[void]$sb.AppendLine('')
[void]$sb.AppendLine('</PLUGIN>')

[System.IO.File]::WriteAllText($out, $sb.ToString(), (New-Object System.Text.UTF8Encoding($false)))
Write-Host "Built: $out"
