# Called by build_windows.ps1 after Flutter has made the copy for the Store.
param([string] $bundle, [version] $version, [string] $output)
$ErrorActionPreference = 'Stop'
$sdk = & "$PSScriptRoot\windows_sdk.ps1" makepri makeappx
$folder = "$env:TEMP\msix"
if (Test-Path $output) { Remove-Item $output }
if (Test-Path $folder) { Remove-Item $folder -Recurse -Force }
Copy-Item "$PSScriptRoot\..\..\apps\client\windows\msix" $folder -Recurse

$file = "$folder\AppxManifest.xml"
[xml]$manifest = Get-Content $file -Encoding UTF8 -Raw
$identity = $manifest.Package.Identity
# The first number may never be zero. The fourth belongs to the Store.
if ($version.Major -ge 65535 -or $version.Minor -gt 65535 -or $version.Build -lt 0 -or $version.Build -gt 65535 -or $version.Revision -ne -1) {
  throw "The app version $version does not fit the Microsoft Store. See docs/design.md"
}
$identity.Version = "$($version.Major + 1).$($version.Minor).$($version.Build).0"
if ($env:MSIX_IDENTITY_NAME -and $env:MSIX_PUBLISHER -and $env:MSIX_PUBLISHER_DISPLAY_NAME) {
  $identity.SetAttribute('Name', $env:MSIX_IDENTITY_NAME)
  $identity.Publisher = $env:MSIX_PUBLISHER
  $manifest.Package.Properties.PublisherDisplayName = $env:MSIX_PUBLISHER_DISPLAY_NAME
} elseif ($env:MSIX_IDENTITY_NAME -or $env:MSIX_PUBLISHER -or $env:MSIX_PUBLISHER_DISPLAY_NAME) {
  throw 'Set MSIX_IDENTITY_NAME, MSIX_PUBLISHER and MSIX_PUBLISHER_DISPLAY_NAME together, or leave all three out to try it'
} else {
  Write-Warning 'This MSIX has a test identity. Set all three values from Partner Center before submitting it'
}
$manifest.Save($file)

# Only the icons need an index. Flutter finds its own pictures and words.
Write-Host "Indexing the icons of $($identity.GetAttribute('Name')) $($identity.Version)"
Invoke-Program "$sdk\makepri.exe" @('new', '/pr', $folder, '/cf', "$PSScriptRoot\windows_resources.xml", '/of', "$folder\resources.pri")
Copy-Item "$bundle\*" $folder -Recurse -Force
foreach ($part in Get-ChildItem $folder -File -Recurse -Force) {
  $content = [Text.Encoding]::ASCII.GetString([IO.File]::ReadAllBytes($part.FullName))
  if ($content.Contains('latest/download/newest.json')) { throw "$part still looks for new versions" }
  if ($content.Contains('client/google_cast') -or $content.Contains('com.google.android.gms.cast')) {
    throw "$part still uses Google's code for casting"
  }
}
Write-Host "Packing $output"
Invoke-Program "$sdk\makeappx.exe" @('pack', '/d', $folder, '/p', $output, '/h', 'SHA256')
Remove-Item $folder -Recurse -Force
