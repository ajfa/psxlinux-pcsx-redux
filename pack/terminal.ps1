# Serial console for PSXLinux: connects to PCSX-Redux's emulated serial port (SIO1 over TCP,
# port 6699) and acts as keyboard and screen. Enter sends CR, Backspace sends DEL.
# -Test "sec:text|sec:text" types the given text at those seconds (unattended test).
param([int]$Port = 6699, [string]$Test, [int]$Seconds = 0)
$ErrorActionPreference = 'Stop'
$latin1 = [Text.Encoding]::GetEncoding(28591)
try { [Console]::OutputEncoding = $latin1 } catch {}
$Host.UI.RawUI.WindowTitle = 'PSXLinux - serial console'
Write-Host 'Waiting for the PlayStation (emulated serial port)...'
$client = $null
for ($i = 0; $i -lt 600 -and -not $client; $i++) {
  try { $client = New-Object Net.Sockets.TcpClient('127.0.0.1', $Port) } catch { Start-Sleep -Milliseconds 500 }
}
if (-not $client) { Write-Host 'Could not connect to PCSX-Redux.'; exit 1 }
Write-Host 'Connected. The system takes about two minutes to reach the prompt (#).'
Write-Host ''
$net = $client.GetStream()
$buf = New-Object byte[] 4096
$start = Get-Date
$pending = @()
if ($Test) { foreach ($p in $Test.Split([char]124)) { $s, $t = $p -split ':', 2; $pending += ,@([double]$s, $t) } }
else { [Console]::TreatControlCAsInput = $true }
function Send([byte[]]$b) { $net.Write($b, 0, $b.Length) }
while ($client.Connected) {
  $busy = $false
  while ($net.DataAvailable) {
    $n = $net.Read($buf, 0, $buf.Length)
    if ($n -le 0) { break }
    [Console]::Write(($latin1.GetString($buf, 0, $n) -replace "`0", ''))
    $busy = $true
  }
  $now = ((Get-Date) - $start).TotalSeconds
  if ($Test) {
    while ($pending.Count -gt 0 -and $pending[0][0] -le $now) {
      foreach ($c in ($pending[0][1] -replace '\\r', "`r").ToCharArray()) { Send @([byte][char]$c); Start-Sleep -Milliseconds 30 }
      $pending = @($pending | Select-Object -Skip 1)
    }
    if ($Seconds -gt 0 -and $now -ge $Seconds) { break }
  } else {
    while ([Console]::KeyAvailable) {
      $k = [Console]::ReadKey($true)
      switch ($k.Key) {
        'Enter'     { Send @(13) }
        'Backspace' { Send @(127) }
        'Tab'       { Send @(9) }
        'Escape'    { Send @(27) }
        default     { if ([int]$k.KeyChar -gt 0) { Send @([byte]([int]$k.KeyChar -band 0xff)) } }
      }
      $busy = $true
    }
  }
  if (-not $busy) { Start-Sleep -Milliseconds 15 }
}
$client.Close()
