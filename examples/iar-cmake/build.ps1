<#
.SYNOPSIS
  Build examples\iar-cmake with iccarm (CMake preset "default", Ninja, 4 jobs).
  Runs from the script's folder and restores the caller's current directory.
.EXAMPLE
  .\build.ps1            # incremental build
  .\build.ps1 -Clean     # clean, then build
  .\build.ps1 -Reconfigure -Jobs 8
#>
param(
  [switch]$Clean,
  [switch]$Reconfigure,
  [int]$Jobs = 0   # 0 = use the preset (4)
)

$ErrorActionPreference = 'Stop'

$cm = Join-Path $env:ProgramFiles 'CMake\bin\cmake.exe'
if (-not (Test-Path $cm)) { $cm = 'cmake' }

Push-Location $PSScriptRoot
try {
  if ($Reconfigure -and (Test-Path build)) { Remove-Item -Recurse -Force build }
  if (-not (Test-Path build\CMakeCache.txt)) {
    & $cm --preset default
    if ($LASTEXITCODE) { exit $LASTEXITCODE }
  }

  if ($Clean) {
    & $cm --build --preset default --target clean | Out-Null
  }

  $buildArgs = @('--build', '--preset', 'default')
  if ($Jobs -gt 0) { $buildArgs += @('--parallel', $Jobs) }

  $sw = [Diagnostics.Stopwatch]::StartNew()
  & $cm @buildArgs
  $rc = $LASTEXITCODE
  "{0:n1}s  exit={1}" -f $sw.Elapsed.TotalSeconds, $rc
  exit $rc
}
finally {
  Pop-Location
}
