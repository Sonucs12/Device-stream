$ErrorActionPreference = 'Stop'
$vpk = Join-Path $env:USERPROFILE '.dotnet\tools\vpk.exe'
$workspace = Join-Path $env:RUNNER_TEMP 'DeviceStream-Velopack-smoke'
$app = Join-Path $workspace 'app'
$feed = Join-Path $workspace 'feed'
$empty = Join-Path $workspace 'offline'
$install = Join-Path $env:LOCALAPPDATA 'Sonucs12.DeviceStream'
if (Test-Path $install) { throw 'Smoke test requires a clean runner installation' }
New-Item -ItemType Directory -Force -Path $app, $feed, $empty | Out-Null
dart compile exe tool/velopack_smoke.dart -o "$app/smoke.exe"
if ($LASTEXITCODE -ne 0) { throw 'Could not compile smoke harness' }
Copy-Item 'build/windows/x64/runner/Release/devicestream_velopack.dll' $app
function Pack-Smoke($version) {
  & $vpk pack --packId Sonucs12.DeviceStream --packTitle DeviceStream --packVersion "0.1.$version" --packDir $app --mainExe smoke.exe --runtime win-x64 --channel win --noPortable --outputDir $feed
  if ($LASTEXITCODE -ne 0) { throw "Smoke packaging failed: $version" }
}
try {
  Set-Content -NoNewline -Path "$app/version.txt" -Value '1'
  Pack-Smoke 1
  $setup = @(Get-ChildItem $feed -File -Filter '*Setup.exe')
  if ($setup.Count -ne 1) { throw 'Smoke setup missing' }
  $process = Start-Process $setup[0].FullName -ArgumentList '--silent' -Wait -PassThru
  if ($process.ExitCode -ne 0) { throw "Smoke setup failed: $($process.ExitCode)" }
  $exe = Join-Path $install 'current/smoke.exe'
  if (!(Test-Path $exe)) { throw 'Setup did not install the smoke application' }
  $sentinel = Join-Path $install 'preserve.txt'
  Set-Content -NoNewline -Path $sentinel -Value 'keep'
  Set-Content -NoNewline -Path "$app/version.txt" -Value '2'
  Pack-Smoke 2
  if (!(Get-ChildItem $feed -File -Filter '*-delta.nupkg')) { throw 'No differential package generated' }
  & $exe download $feed
  if ($LASTEXITCODE -ne 0) { throw 'Velopack download test failed' }
  # Remove the source from the test path; only the installed package cache may be used.
  $marker = Join-Path $install 'restarted.txt'
  if (Test-Path $marker) { Remove-Item $marker -Force }
  & $exe apply $empty
  if ($LASTEXITCODE -ne 0) { throw 'Cached installation test failed' }
  $deadline = [DateTime]::UtcNow.AddSeconds(90)
  while ([DateTime]::UtcNow -lt $deadline) {
    if ((Test-Path $marker) -and (Get-Content $marker -Raw) -eq '2') { break }
    Start-Sleep -Milliseconds 300
  }
  if (!(Test-Path $marker) -or (Get-Content $marker -Raw) -ne '2') { throw 'Updated application did not restart from build 2' }
  if ((Get-Content $sentinel -Raw) -ne 'keep') { throw 'Data outside current directory was not preserved' }
  Write-Host 'Velopack setup, delta package, offline cached apply and restart passed.'
} catch {
  Get-ChildItem $install, "$env:LOCALAPPDATA/velopack" -Filter '*.log' -Recurse -ErrorAction SilentlyContinue | ForEach-Object {
    Write-Host $_.FullName
    Get-Content $_.FullName -Tail 100 -ErrorAction SilentlyContinue
  }
  throw
}
