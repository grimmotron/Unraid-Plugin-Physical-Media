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

# ---------------------------------------------------------------------------
# EDIT PER RELEASE. Only the newest version note and ONE joke are written into
# the .plg on every build, so <CHANGES> never grows without bound; older notes
# and jokes are intentionally dropped each time (per user request).
# Keep these strings free of apostrophes (single-quoted PowerShell).
# ---------------------------------------------------------------------------
$releaseNote = 'Rename and Reset name now delete the old unit folder instead of leaving the old name behind in the file explorer; unit folders and volume folders are now owned by nobody, the same owner Unassigned Devices shares show, so the file explorer stops reporting a different owner; every start and cleanup log line now carries the plugin version, and the plugin page shows it too, so the syslog finally tells you which build actually ran; release notes keep the joke spaced out where it belongs.'
$releaseJoke = 'What actually changed here: the rename code ran rmdir on a folder that still carried its own hidden marker file, so the old name stuck around like a shit houseguest who never takes the hint - now it gets evicted for real. And because we got sick of guessing which build the server was running, every log line and the plugin page now carry the version number, which is more honesty than the Main tab has ever shown us. The floppy drive, meanwhile, remains the only device in this house that can be wronged by a single write-protect tab and still take it personally.'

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
[void]$sb.AppendLine("- $version - $releaseNote")
[void]$sb.AppendLine('')
[void]$sb.AppendLine($releaseJoke)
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
    # Stamp the build version into every source file (PM_VERSION in scripts,
    # page footer) so the running server can prove which build it executes.
    $content = $content -replace '__PM_VERSION__', $version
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
