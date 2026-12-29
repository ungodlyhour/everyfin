# Run in Windows PowerShell as an administrator, in a fresh account, after the build with FOR_SHOPS=yes.
# Only the copy in the temporary folder is signed.
#Requires -RunAsAdministrator
param([switch] $TryIt)

$ErrorActionPreference = 'Stop'
$source = "$PSScriptRoot\..\apps\client\build\windows\everyfin.msix"
$sdk = & "$PSScriptRoot\toolchain\windows_sdk.ps1" signtool
$previous = "$env:LOCALAPPDATA\org.everyfin"
if ((Test-Path $previous) -or (Get-Process everyfin -ErrorAction SilentlyContinue)) {
  throw 'Try the package in a fresh Windows account, without any other copy of Everyfin'
}

Add-Type -AssemblyName System.IO.Compression.FileSystem
Add-Type -AssemblyName System.Security
$zip = [IO.Compression.ZipFile]::OpenRead($source)
try {
  if ($zip.GetEntry('AppxSignature.p7x')) { throw "$source should be unsigned for Partner Center" }
  foreach ($file in 'AppxManifest.xml', 'resources.pri', 'everyfin.exe', 'data/app.so', 'libmpv-2.dll', 'licences/mpv.txt') {
    if (-not $zip.GetEntry($file)) { throw "The MSIX is missing $file" }
  }
  $manifest = New-Object System.Xml.XmlDocument
  $manifest.Load($zip.GetEntry('AppxManifest.xml').Open())
} finally { $zip.Dispose() }
$name = $manifest.Package.Identity.GetAttribute('Name')
$app = $manifest.Package.Applications.Application
if (Get-AppxPackage -Name $name) { throw "$name is already installed. Use a fresh Windows account" }

$work = (New-Item -ItemType Directory -Path "$env:TEMP\everyfin-$([guid]::NewGuid())").FullName
$copy = "$work\everyfin.msix"
$certificate = $null
$trusted = $null
$process = $null
$dummyFolder = $null
$stage = 'sign a copy'
try {
  Copy-Item $source $copy
  $certificate = New-SelfSignedCertificate -Type Custom -Subject $manifest.Package.Identity.Publisher `
    -CertStoreLocation Cert:\CurrentUser\My -KeyUsage DigitalSignature -KeyExportPolicy NonExportable `
    -TextExtension @('2.5.29.37={text}1.3.6.1.5.5.7.3.3', '2.5.29.19={text}') -NotAfter (Get-Date).AddHours(1)
  & "$sdk\signtool.exe" sign /fd SHA256 /sha1 $certificate.Thumbprint $copy
  if ($LASTEXITCODE -ne 0) { throw "signtool ended with $LASTEXITCODE" }
  $stage = 'trust the test certificate'
  Export-Certificate -Cert $certificate -FilePath "$work\test.cer" | Out-Null
  $trusted = Import-Certificate -FilePath "$work\test.cer" -CertStoreLocation Cert:\LocalMachine\TrustedPeople

  $stage = 'install the signed copy with Add-AppxPackage'
  Write-Host "Installing $name"
  Add-AppxPackage -Path $copy
  $installed = Get-AppxPackage -Name $name
  if (-not $installed) { throw 'The package is missing after installation' }
  $family = $installed.PackageFamilyName
  $exe = Join-Path $installed.InstallLocation $app.Executable
  $data = "$env:LOCALAPPDATA\Packages\$family\LocalState\org.everyfin"
  if (Test-Path "$data\settings.json") { throw 'The package already has settings before its first start' }

  $stage = 'prepare settings as the installer would leave them'
  $dummyFolder = New-Item -ItemType Directory -Path $previous
  $previousId = [guid]::NewGuid().ToString('N')
  $example = @{ device_id = $previousId; app_icon = 'bright' } | ConvertTo-Json
  $sealed = [Security.Cryptography.ProtectedData]::Protect([Text.Encoding]::UTF8.GetBytes($example), $null, 'CurrentUser')
  [IO.File]::WriteAllBytes("$previous\settings.json", $sealed)
  $original = (Get-FileHash "$previous\settings.json").Hash

  # Start with the identity of the installed app, also where there is no Explorer to open the Start menu.
  $stage = "start $family!$($app.Id)"
  Write-Host "Starting $exe as $family!$($app.Id)"
  Invoke-CommandInDesktopPackage -PackageFamilyName $family -AppId $app.Id -Command $exe
  $process = Get-Process everyfin -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $exe }
  if (-not $process) { throw 'The installed program is not running' }
  $stage = 'keep the window open'
  if ($process.WaitForExit(10000)) { throw "Everyfin ended within ten seconds with $($process.ExitCode)" }
  $process.Refresh()
  if ($process.MainWindowHandle -eq [IntPtr]::Zero -or -not $process.Responding) { throw 'Everyfin has no responsive window' }
  $stage = 'check that the package has its own settings'
  if ((Get-FileHash "$previous\settings.json").Hash -ne $original) {
    throw "The package changed the installer's settings"
  }
  $kept = [IO.File]::ReadAllBytes("$data\settings.json")
  $plain = [Security.Cryptography.ProtectedData]::Unprotect($kept, $null, 'CurrentUser')
  $settings = [Text.Encoding]::UTF8.GetString($plain) | ConvertFrom-Json
  if ($settings.app_icon -eq 'bright') { throw "The package took the installer's icon" }
  if ($settings.device_id -eq $previousId) { throw "The package took the installer's device ID" }
  if ($settings.device_id -notmatch '^[0-9a-f]{32}$') { throw "No new device ID in $data\settings.json" }
  Write-Host 'Everyfin has its own settings and device ID and its window is still open'
  if ($TryIt) { Read-Host 'Try the app, then press Enter here to remove it' | Out-Null }
} catch {
  throw "Could not $stage. $_"
} finally {
  try {
    if ($process -and -not $process.HasExited) {
      if (-not $process.CloseMainWindow() -or -not $process.WaitForExit(8000)) { $process.Kill() }
    }
    Write-Host "Removing $name"
    Get-AppxPackage -Name $name | Remove-AppxPackage
    if (Get-AppxPackage -Name $name) { throw "$name is still installed after Remove-AppxPackage" }
  } finally {
    if ($trusted) { Remove-Item "Cert:\LocalMachine\TrustedPeople\$($trusted.Thumbprint)" }
    if ($certificate) { Remove-Item "Cert:\CurrentUser\My\$($certificate.Thumbprint)" -DeleteKey }
    if ($dummyFolder) {
      [IO.File]::Delete("$previous\settings.json")
      [IO.Directory]::Delete($dummyFolder.FullName)
    }
    Remove-Item $work -Recurse -Force
  }
}
