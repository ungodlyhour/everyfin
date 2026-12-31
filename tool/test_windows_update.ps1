# Windows PowerShell, on an isolated test PC with a fresh account and an unlocked desktop.
# Both builds have Install. Run as administrator only to trust a short-lived test certificate without a prompt.
# powershell -ExecutionPolicy Bypass -File tool\test_windows_update.ps1 <old setup.exe> <new setup.exe>
#Requires -RunAsAdministrator
param([Parameter(Mandatory, Position=0)][string] $Old, [Parameter(Mandatory, Position=1)][string] $New)

$ErrorActionPreference = 'Stop'
$deadline = [DateTime]::UtcNow.AddMinutes(4)
$beforeFile = Get-Item -LiteralPath $Old
$afterFile = Get-Item -LiteralPath $New
function Read-Version($file) {
  $v = $file.VersionInfo
  $original = [string]$v.OriginalFilename
  Write-Host "$file OriginalFilename='$original' ($($original.Length) characters), version $($v.FileVersion)"
  if ($original.TrimEnd([char[]]@(0,32)) -cne 'org.everyfin-inno-setup.exe') { throw "$file must be built with Install" }
  "$($v.FileMajorPart).$($v.FileMinorPart).$($v.FileBuildPart)"
}
$before = Read-Version $beforeFile
$after = Read-Version $afterFile
if ([version]$before -ge [version]$after) { throw "$after must be newer than $before" }
$key = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\org.everyfin_is1'
$runOnce = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\RunOnce'
$repairPrefix = '!org.everyfin.repair.'
function Get-Repairs {
  (Get-ItemProperty -LiteralPath $runOnce -ErrorAction SilentlyContinue).PSObject.Properties |
    Where-Object { $_.Name -like "$repairPrefix*" }
}
$data = "$env:LOCALAPPDATA\org.everyfin"
if ((Get-Repairs) -or (Test-Path $key) -or (Test-Path $data) -or (Test-Path 'HKCU:\Software\Classes\everyfin') -or
    (Get-Process everyfin -ErrorAction SilentlyContinue)) {
  throw 'Use a fresh test account with no other copy of Everyfin'
}

# Only the app we start uses this loopback proxy. It never forwards anything or changes DNS.
Add-Type -AssemblyName System.Security
Add-Type -TypeDefinition @'
using System;
using System.Collections.Concurrent;
using System.IO;
using System.Net;
using System.Net.Security;
using System.Net.Sockets;
using System.Runtime.InteropServices;
using System.Security.Authentication;
using System.Security.Cryptography.X509Certificates;
using System.Text;
using System.Threading;

public class UpdatePage : IDisposable {
    readonly TcpListener listener = new TcpListener(IPAddress.Loopback, 0);
    readonly X509Certificate2 certificate;
    readonly string path;
    public readonly AutoResetEvent Changed = new AutoResetEvent(false);
    public readonly ConcurrentQueue<string> Seen = new ConcurrentQueue<string>();
    public byte[] Setup;
    public byte[] Manifest;
    public int Port { get { return ((IPEndPoint)listener.LocalEndpoint).Port; } }

    public UpdatePage(X509Certificate2 certificate, string path) {
        this.certificate = certificate;
        this.path = path;
        listener.Start();
        ThreadPool.QueueUserWorkItem(delegate {
            try {
                while (true) {
                    var client = listener.AcceptTcpClient();
                    ThreadPool.QueueUserWorkItem(Answer, client);
                }
            } catch (SocketException) {} catch (ObjectDisposedException) {}
        });
    }

    public void Dispose() { listener.Stop(); }

    static string Headers(Stream stream) {
        var text = new StringBuilder();
        while (text.Length < 32768) {
            int next = stream.ReadByte();
            if (next == -1) break;
            text.Append((char)next);
            if (next == 10 && text.Length >= 4 && text.ToString(text.Length - 4, 4) == "\r\n\r\n") return text.ToString();
        }
        throw new IOException("Incomplete request");
    }

    static void Write(Stream stream, string text) {
        byte[] bytes = Encoding.ASCII.GetBytes(text);
        stream.Write(bytes, 0, bytes.Length);
    }

    void Answer(object state) {
        using (var client = (TcpClient)state) {
            client.ReceiveTimeout = client.SendTimeout = 10000;
            try {
                Stream stream = client.GetStream();
                string request = Headers(stream);
                bool releases = request.StartsWith("CONNECT github.com:443 ");
                if (releases) {
                    Write(stream, "HTTP/1.1 200 Connection Established\r\n\r\n");
                    var tls = new SslStream(stream, false);
                    tls.AuthenticateAsServer(certificate, false, SslProtocols.Tls12, false);
                    stream = tls;
                    request = Headers(stream);
                }
                string address = request.Split(' ')[1].Split('?')[0];
                byte[] content = null;
                if (releases) {
                    Seen.Enqueue(address);
                    if (address == "/ungodlyhour/everyfin/releases/latest/download/newest.json") content = Manifest;
                    if (address == path) content = Setup;
                } else {
                    string json = null;
                    if (address == "/UserViews" && request.Contains("Token=\"test\"")) {
                        foreach (var part in request.Split('"')) {
                            Version v;
                            if (Version.TryParse(part, out v) && v.Build >= 0) Seen.Enqueue("Signed in " + part);
                        }
                    }
                    if (address == "/Users/Me") json = "{\"Id\":\"viewer\",\"Name\":\"Viewer\",\"Policy\":{}}";
                    if (address == "/Items/Latest") json = "[{\"Id\":\"one\",\"Name\":\"A film\",\"Type\":\"Movie\"}]";
                    if (address.StartsWith("/DisplayPreferences/")) json = "{\"CustomPrefs\":{}}";
                    if (address == "/UserViews" || address == "/UserItems/Resume" || address == "/Shows/NextUp" || address == "/Items")
                        json = "{\"Items\":[],\"TotalRecordCount\":0}";
                    if (json != null) content = Encoding.UTF8.GetBytes(json);
                }
                if (content == null) {
                    Write(stream, "HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n");
                } else {
                    Write(stream, "HTTP/1.1 200 OK\r\nConnection: close\r\nContent-Length: " + content.Length +
                        "\r\nContent-Type: " + (content == Setup ? "application/octet-stream" : "application/json") + "\r\n\r\n");
                    stream.Write(content, 0, content.Length);
                }
                stream.Close();
            } catch (Exception e) { Seen.Enqueue(e.Message); }
            finally { Changed.Set(); }
        }
    }

    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr window);
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern IntPtr GetWindow(IntPtr window, int which);
    [DllImport("user32.dll")] static extern bool PostMessage(IntPtr window, int message, int key, int details);
    public static bool Enter(IntPtr window) {
        IntPtr view = GetWindow(window, 5);
        return view != IntPtr.Zero && window == GetForegroundWindow() &&
            PostMessage(view, 0x100, 13, 0x1c0001) && PostMessage(view, 0x101, 13, unchecked((int)0xc01c0001));
    }
}
'@

function Wait-For([string] $what, [scriptblock] $condition) {
  Write-Host "Waiting for $what"
  $until = [DateTime]::UtcNow.AddSeconds(45)
  do {
    if (& $condition) { return }
    $null = $page.Changed.WaitOne(100)
  } while ([DateTime]::UtcNow -lt $until -and [DateTime]::UtcNow -lt $deadline)
  throw "Timed out waiting for $what. Requests: $($page.Seen.ToArray() -join ', ')"
}

function Wait-ProcessExit($process, $what, $limit = $deadline) {
  $remaining = [int]($limit - [DateTime]::UtcNow).TotalMilliseconds
  if (-not $process.WaitForExit([Math]::Max(1, [Math]::Min(45000, $remaining)))) {
    & taskkill.exe /PID $process.Id /T /F
    throw "$what did not finish"
  }
  if ($process.ExitCode -ne 0) { throw "$what ended with $($process.ExitCode)" }
}

function Invoke-Setup([string] $file, [string[]] $options, $limit = $deadline) {
  $arguments = $options + @('/SP-', '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART')
  Wait-ProcessExit ([Diagnostics.Process]::Start($file, ($arguments -join ' '))) $file $limit
}

function Write-Viewer {
  $account = @{ serverId='home'; serverName='Home'; userId='viewer'; userName='Viewer'; token='test'
    baseUrl="http://127.0.0.1:$($page.Port)" }
  $json = @{ accounts=(ConvertTo-Json -InputObject @($account) -Compress); active_account='home/viewer'
    app_icon='moonlight' } | ConvertTo-Json
  $sealed = [Security.Cryptography.ProtectedData]::Protect([Text.Encoding]::UTF8.GetBytes($json), $null, 'CurrentUser')
  [IO.File]::WriteAllBytes("$data\settings.json", $sealed)
}

function Read-Settings {
  $file = [IO.File]::Open("$data\settings.json", 'Open', 'Read', 'ReadWrite, Delete')
  try {
    $bytes = [IO.BinaryReader]::new($file).ReadBytes($file.Length)
    $plain = [Security.Cryptography.ProtectedData]::Unprotect($bytes, $null, 'CurrentUser')
    [Text.Encoding]::UTF8.GetString($plain) | ConvertFrom-Json
  } finally { $file.Dispose() }
}

function Get-Notes {
  $notes = (Read-Settings).new_version
  if ($notes) { $notes | ConvertFrom-Json }
}

function Test-Clean {
  -not (Get-ChildItem -LiteralPath $app -Force -Filter '.everyfin-update-*') -and
    -not ((Read-Settings).PSObject.Properties.Name -like 'windows_update:*') -and
    -not (Get-Repairs) -and
    -not (Get-Process everyfin-update -ErrorAction SilentlyContinue)
}

function Close-Everyfin {
  foreach ($copy in Get-Process everyfin -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $exe }) {
    if (-not $copy.CloseMainWindow() -or -not $copy.WaitForExit(8000)) { $copy.Kill() }
  }
}

function Get-ProgramHashes {
  $files = @($exe) + [IO.Directory]::GetFiles($app, '*.dll')
  foreach ($part in 'data', 'licences') {
    $files += [IO.Directory]::GetFiles("$app\$part", '*', 'AllDirectories')
  }
  Get-FileHash -LiteralPath $files -Algorithm SHA256 | ForEach-Object { "$($_.Path) $($_.Hash)" }
}

function Test-Repair($folder, $registration, $reference) {
  $helper = "$folder\everyfin-update.exe"
  $command = $registration.Value
  if ($command -ne ('"' + $helper + '" --repair')) { throw "Unexpected RunOnce command '$command'" }
  Write-Host "[$case] Running the saved sign-in command $command"
  Wait-ProcessExit ([Diagnostics.Process]::Start($helper, '--repair')) 'Repair'
  # Windows deletes a value beginning with ! after the command finishes.
  if ($case -eq 'interrupted') { Remove-ItemProperty -LiteralPath $runOnce -Name $registration.Name }
  if (Test-Path "$folder\restoring") { throw 'Repair left its marker' }
  Write-Host "[$case] Running it again and comparing every program file with a good copy of $expected"
  Wait-ProcessExit ([Diagnostics.Process]::Start($helper, '--repair')) 'Repeated repair'
  if (Get-Process everyfin -ErrorAction SilentlyContinue) { throw 'Repair opened a window at sign-in' }
  $changed = Compare-Object $reference (Get-ProgramHashes)
  if ($changed) { throw "Repair changed files: $($changed.InputObject -join ', ')" }
}

function Test-Update([string] $case) {
  Write-Host "[$case] Installing $before for the current account in $app"
  Invoke-Setup $beforeFile.FullName @("/DIR=`"$app`"")
  $entry = Get-ItemProperty $key
  $uninstall = (Get-Item -LiteralPath "$app\unins000.exe").VersionInfo
  Write-Host "[$case] $($entry.UninstallString), DisplayVersion=$($entry.DisplayVersion), ProductVersion=$($uninstall.ProductVersion)"
  if ($entry.InstallLocation.TrimEnd('\') -ne $app) { throw 'Unexpected uninstall key' }
  if ($case -eq 'interrupted') { $original = Get-ProgramHashes }
  $interrupt = $case -in 'interrupted', 'manual install'
  $page = [UpdatePage]::new($certificate, "/ungodlyhour/everyfin/releases/download/v$after/$name")
  $lock = $null
  $loader = $null
  try {
    Write-Host "[$case] Serving newest.json, $name and Jellyfin on loopback port $($page.Port)"
    Write-Viewer
    $payload = [IO.File]::ReadAllBytes($afterFile.FullName)
    # Damage the packed data, leaving the loader and its version information intact. For 'setup fails' the
    # page vouches for those very bytes, so it is Setup that fails, after the earlier files were put aside.
    if ($case -in 'broken download', 'setup fails') {
      $index = $payload.Length - 65536
      $payload[$index] = $payload[$index] -bxor 1
    }
    $hash = (Get-FileHash -LiteralPath $afterFile.FullName).Hash
    if ($case -eq 'setup fails') {
      $hash = [BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash($payload)).Replace('-', '')
    }
    $page.Setup = $payload
    $manifest = @{ version=$after; files=@{ $name=@{ size=$payload.Length; sha256=$hash.ToLowerInvariant() } } }
    $page.Manifest = [Text.Encoding]::UTF8.GetBytes(($manifest | ConvertTo-Json -Depth 4))

    $start = [Diagnostics.ProcessStartInfo]::new($exe)
    $start.UseShellExecute = $false
    $start.EnvironmentVariables['https_proxy'] = "127.0.0.1:$($page.Port)"
    $start.EnvironmentVariables['no_proxy'] = '127.0.0.1'
    $first = [Diagnostics.Process]::Start($start)
    Wait-For "the first window of $before" { $first.Refresh(); $first.MainWindowHandle -ne [IntPtr]::Zero }
    $null = [UpdatePage]::SetForegroundWindow($first.MainWindowHandle)
    Wait-For "a signed-in request from $before and the offer of $after" {
      $page.Seen.ToArray() -contains "Signed in $before" -and (Get-Notes).saidVersion -eq $after
    }
    $said = (Get-Notes).saidAt
    $visits = @($page.Seen.ToArray() -eq "Signed in $before").Count
    if ($interrupt -or $case -eq 'second start') {
      # Inno retries replacing this file at the end. Keep Setup there until the two processes overlap.
      $lock = [IO.File]::Open("$app\unins000.exe", 'Open', 'Read', 'Read')
    }
    Write-Host "[$case] Pressing Install once"
    if (-not [UpdatePage]::Enter($first.MainWindowHandle)) { throw 'Cannot send Enter to the app in front' }
    Wait-For "the download of $name" { $page.Seen.ToArray() -like "*/$name" }
    if (@($page.Seen.ToArray() -like '*/newest.json').Count -ne 2) { throw 'The offer was not checked again' }
    $expected = $before
    if ($case -eq 'broken download') {
      Wait-For 'the refused download to go away' { $null -eq (Get-Notes).wish -and (Test-Clean) }
      if ($first.HasExited) { throw 'The app closed for a broken download' }
    } else {
      if ($case -in 'success', 'second start', 'manual install') { $expected = $after }
      Wait-For 'the original process to exit normally' { $first.HasExited }
      if ($first.ExitCode -ne 0) { throw "Everyfin ended with $($first.ExitCode)" }
      if ($lock) {
        $folder = (Get-ChildItem -LiteralPath $app -Directory -Force -Filter '.everyfin-update-*').FullName
        # 'installing' means that the old files are all out of the way. The helper in data is installed last.
        $part = if ($interrupt) { $exe } else { "$app\data\everyfin-update.exe" }
        Wait-For "Setup to unpack $part while repair is registered" {
          (Test-Path "$folder\installing") -and (Test-Path "$folder\restoring") -and (Test-Path $part) -and (Get-Repairs)
        }
        $registration = Get-Repairs
        $suffix = (Split-Path -Leaf $folder).Substring('.everyfin-update-'.Length)
        if (!$suffix -or $registration.Name -ne "$repairPrefix$suffix") { throw 'Wrong RunOnce name' }
        $loader = Get-Process setup | Where-Object { $_.Path -eq "$folder\setup.exe" }
        if (!$loader) { throw 'Setup finished too soon' }
        $null = $loader.Handle
        if ($interrupt) {
          # The part that unpacks. Asking Windows for the children by their parent can take longer than Setup waits for the file.
          $children = @(Get-Process -Name setup.tmp -ErrorAction SilentlyContinue)
          if (!$children.Count) { throw 'Setup has no child process' }
          foreach ($child in $children) { $null = $child.Handle }
          Write-Host "[$case] Stopping only the helper while Setup is unpacking"
          $helper = Get-Process everyfin-update | Where-Object { $_.Path -eq "$folder\everyfin-update.exe" }
          $helper.Kill()
          if (!$helper.WaitForExit(3000)) { throw 'The helper is still running' }
          if (!(Test-Path "$folder\restoring") -or !(Get-Repairs)) { throw 'Repair was lost' }
          if (!$loader.HasExited -or ($children | Where-Object { !$_.HasExited })) {
            throw 'Setup or its child survived the helper'
          }
          Write-Host "[$case] Setup and its child ended with the helper"
        } else {
          Write-Host '[second start] Opening Everyfin again while Setup still has the turn'
          $second = [Diagnostics.Process]::Start($start)
        }
        $lock.Dispose()
        $lock = $null
        if ($interrupt) {
          if ($case -eq 'manual install') {
            Write-Host "[$case] Installing $after by hand before the sign-in command runs"
            Invoke-Setup $afterFile.FullName @("/DIR=`"$app`"")
            if ((Test-Path "$folder\restoring") -or (Get-Repairs)) { throw 'Setup left a repair pending' }
            $original = $newFiles
          }
          Test-Repair $folder $registration $original
          Write-Host "[$case] Opening $expected"
          $null = [Diagnostics.Process]::Start($start)
        } else {
          Wait-ProcessExit $loader 'Setup'
        }
      }
      Wait-For "one running copy of $expected with no leftover files" {
        $copies = @(Get-Process everyfin -ErrorAction SilentlyContinue)
        $copies.Count -eq 1 -and $copies[0].Path -eq $exe -and $copies[0].MainWindowHandle -ne [IntPtr]::Zero -and
          $page.Seen.ToArray() -contains "Signed in $expected" -and (Test-Clean)
      }
      if ($case -in 'setup fails', 'interrupted') {
        Wait-For 'the earlier copy to sign in and offer the update again' {
          $notes = Get-Notes
          @($page.Seen.ToArray() -eq "Signed in $before").Count -gt $visits -and
            $notes.saidVersion -eq $after -and $notes.saidAt -ne $said -and $null -eq $notes.wish
        }
      }
    }
    $running = @(Get-Process everyfin)
    $v = (Get-Item -LiteralPath $exe).VersionInfo
    if ($running.Count -ne 1 -or $running[0].Path -ne $exe -or !$running[0].Responding -or
        "$($v.FileMajorPart).$($v.FileMinorPart).$($v.FileBuildPart)" -ne $expected -or
        (Read-Settings).app_icon -ne 'moonlight' -or !(Test-Clean)) { throw "Expected one clean copy of $expected" }
    if ($case -eq 'success') { $script:newFiles = Get-ProgramHashes }
    Write-Host "[$case] $expected is open, still signed in, with the chosen icon and no files left over"
  } finally {
    if ($lock) { $lock.Dispose() }
    if ($loader -and !$loader.HasExited) { & taskkill.exe /PID $loader.Id /T /F }
    Close-Everyfin
    foreach ($helper in Get-Process everyfin-update -ErrorAction SilentlyContinue) {
      if ($helper.Path -like "$app\.everyfin-update-*\everyfin-update.exe") { & taskkill.exe /PID $helper.Id /T /F }
    }
    $page.Dispose()
  }
}

$name = "everyfin-$after-windows-x64-setup.exe"
$work = (New-Item -ItemType Directory -Path "$env:TEMP\Everyfin test $([guid]::NewGuid())").FullName
$app = "$work\Everyfin"
$exe = "$app\everyfin.exe"
$certificate = $null
$trusted = $null
New-Item -ItemType Directory -Path $data | Out-Null
try {
  Write-Host 'Trusting the temporary HTTPS certificate on this test machine'
  $certificate = New-SelfSignedCertificate -DnsName github.com -Type SSLServerAuthentication -CertStoreLocation Cert:\CurrentUser\My `
    -KeyExportPolicy NonExportable -NotAfter (Get-Date).AddMinutes(6)
  Export-Certificate -Cert $certificate -FilePath "$work\test.cer" | Out-Null
  $trusted = Import-Certificate -FilePath "$work\test.cer" -CertStoreLocation Cert:\LocalMachine\Root
  foreach ($case in 'success', 'broken download', 'setup fails', 'interrupted', 'second start', 'manual install') {
    Test-Update $case
  }
} finally {
  Write-Host 'Removing the temporary certificate and test installation'
  if ($trusted) { Remove-Item "Cert:\LocalMachine\Root\$($trusted.Thumbprint)" }
  if ($certificate) { Remove-Item "Cert:\CurrentUser\My\$($certificate.Thumbprint)" -DeleteKey }
  foreach ($repair in Get-Repairs) {
    if ($repair.Value -like ('"' + $app + '\.everyfin-update-*\everyfin-update.exe" --repair')) {
      Remove-ItemProperty -LiteralPath $runOnce -Name $repair.Name
    }
  }
  if (Test-Path "$app\unins000.exe") { Invoke-Setup "$app\unins000.exe" @() ([DateTime]::UtcNow.AddSeconds(20)) }
  Remove-Item -LiteralPath $data, $work -Recurse -Force
}
Write-Host 'Windows update test passed'
