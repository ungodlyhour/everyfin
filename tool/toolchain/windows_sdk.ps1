# The newest Windows SDK that has all the tools asked for, also when none of them is on PATH.
$kits = Get-ItemPropertyValue 'HKLM:\SOFTWARE\Microsoft\Windows Kits\Installed Roots' KitsRoot10
$versions = Get-ChildItem "$kits\bin" -Directory -Filter '10.*' | Sort-Object { [version]$_.Name } -Descending
foreach ($version in $versions) {
  $folder = "$($version.FullName)\x64"
  if (-not ($args | Where-Object { -not (Test-Path "$folder\$_.exe") })) { return $folder }
}
throw "No Windows SDK in $kits has the x64 tools $args"
