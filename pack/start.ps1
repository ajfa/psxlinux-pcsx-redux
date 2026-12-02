# PSXLinux launcher: opens PCSX-Redux in a window with the kernel and both memory cards, and uses
# this console as the terminal on the PlayStation's serial port.
$ErrorActionPreference = 'Stop'
$pack = Split-Path -Parent $MyInvocation.MyCommand.Path
$emu = Join-Path $pack 'pcsx-redux'
$psx = Join-Path $pack 'psxlinux'
foreach ($f in 'card1.mcd', 'card2.mcd', 'kernel.exe') {
  if (-not (Test-Path -LiteralPath (Join-Path $psx $f))) {
    Write-Host "psxlinux\$f is missing. Restore the cards from cards.zip (see README.txt)."
    exit 1
  }
}
$busy = $false
try { $c = New-Object Net.Sockets.TcpClient('127.0.0.1', 6699); $c.Close(); $busy = $true } catch {}
if ($busy) {
  Write-Host 'Another PCSX-Redux is using the serial port (6699). Close it first.'
  exit 1
}
$arguments = '-run -noupdate -loadexe "{0}" -memcard1 "{1}" -memcard2 "{2}"' -f (Join-Path $psx 'kernel.exe'),
  (Join-Path $psx 'card1.mcd'), (Join-Path $psx 'card2.mcd')
Start-Process -FilePath (Join-Path $emu 'pcsx-redux.exe') -ArgumentList $arguments -WorkingDirectory $emu
& (Join-Path $pack 'terminal.ps1')
