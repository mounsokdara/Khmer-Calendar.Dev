param([Parameter(Mandatory = $true)][string]$Exe)

$ErrorActionPreference = 'Stop'
$path = (Resolve-Path $Exe).Path
$fs = [System.IO.File]::Open($path, 'Open', 'ReadWrite')
try {
  $br = New-Object System.IO.BinaryReader($fs)
  $bw = New-Object System.IO.BinaryWriter($fs)

  $fs.Seek(0x3C, 'Begin') | Out-Null
  $peOffset = $br.ReadInt32()

  $fs.Seek($peOffset, 'Begin') | Out-Null
  if ($br.ReadUInt32() -ne 0x00004550) { throw "Not a PE file: $path" }

  $subsystemPos = $peOffset + 4 + 20 + 68
  $fs.Seek($subsystemPos, 'Begin') | Out-Null
  $old = $br.ReadUInt16()

  if ($old -eq 2) {
    Write-Host "$path already uses the GUI subsystem"
  } elseif ($old -eq 3) {
    $fs.Seek($subsystemPos, 'Begin') | Out-Null
    $bw.Write([UInt16]2)
    $bw.Flush()
    Write-Host "$path switched from console (3) to GUI (2) subsystem"
  } else {
    throw "Unexpected subsystem value $old in $path"
  }
} finally {
  $fs.Close()
}
