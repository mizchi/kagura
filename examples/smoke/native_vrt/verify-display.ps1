# Run the checks and check what the display shows, not only what was rendered.
$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot
New-Item -ItemType Directory -Force output | Out-Null
Add-Type -AssemblyName System.Drawing, System.Windows.Forms

$run = Start-Process ./_build/native/debug/build/mizchi/native_vrt/native_vrt.exe -ArgumentList --window -PassThru -NoNewWindow `
  -RedirectStandardOutput output/run.log -RedirectStandardError output/run.err.log
$null = $run.Handle # keeps ExitCode readable after the process ends

function Test-Color($color, $r, $g, $b) {
  [Math]::Abs($color.R - $r) -le 2 -and [Math]::Abs($color.G - $g) -le 2 -and
    [Math]::Abs($color.B - $b) -le 2
}

$bounds = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
$bitmap = New-Object System.Drawing.Bitmap $bounds.Width, $bounds.Height
$graphics = [System.Drawing.Graphics]::FromImage($bitmap)
$background = 0
$blended = 0
while (-not $run.HasExited) {
  $graphics.CopyFromScreen($bounds.Location, [System.Drawing.Point]::Empty, $bounds.Size)
  $background = 0
  $blended = 0
  # Every fourth pixel both ways: GetPixel is slow.
  for ($y = 0; $y -lt $bounds.Height; $y += 4) {
    for ($x = 0; $x -lt $bounds.Width; $x += 4) {
      $color = $bitmap.GetPixel($x, $y)
      if (Test-Color $color 51 102 153) { $background++ }
      elseif (Test-Color $color 145 120 130) { $blended++ }
    }
  }
  $bitmap.Save("$PWD/output/display.png")
  if ($background -gt 3000 -and $blended -gt 120) { break }
}
if (-not $run.WaitForExit(120000)) { $run.Kill(); throw "native_vrt did not finish" }
Get-Content output/run.log, output/run.err.log
Write-Host "on the display: $background background and $blended blended samples"
if ($run.ExitCode -ne 0) { throw "exit code $($run.ExitCode)" }
if (Select-String -Quiet uncaptured-error output/run.err.log) { throw "wgpu reported an error" }
if ($background -le 3000 -or $blended -le 120) { throw "the scene was not on the display" }
