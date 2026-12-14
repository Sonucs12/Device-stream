$ErrorActionPreference = 'Stop'
$vpk = Join-Path $env:USERPROFILE '.dotnet\tools\vpk.exe'
$release = (Resolve-Path 'build/windows/x64/runner/Release').Path
$out = Join-Path (Get-Location) 'velopack-releases'
$publish = Join-Path (Get-Location) 'velopack-publish'
$version = "0.1.$env:GITHUB_RUN_NUMBER"
$repo = "https://github.com/$env:GITHUB_REPOSITORY"
New-Item -ItemType Directory -Force -Path $out, $publish | Out-Null
# Only the first migration release lacks a previous Velopack feed.
$assets = gh release view --repo $env:GITHUB_REPOSITORY --json assets --jq '.assets[].name'
if ($LASTEXITCODE -ne 0) { throw 'Could not inspect previous GitHub release' }
if ($assets -contains 'releases.win.json') {
  & $vpk download github --repoUrl $repo --outputDir $out --channel win --token $env:GH_TOKEN
  if ($LASTEXITCODE -ne 0) { throw 'Could not retrieve previous Velopack release' }
}
& $vpk pack --packId Sonucs12.DeviceStream --packTitle DeviceStream --packAuthors Sonucs12 --packVersion $version --packDir $release --mainExe device_stream.exe --runtime win-x64 --channel win --noPortable --icon tool/assets/app_icon.ico --framework vcredist143-x64 --outputDir $out
if ($LASTEXITCODE -ne 0) { throw 'Velopack packaging failed' }
$setup = @(Get-ChildItem $out -File -Filter '*Setup.exe')
if ($setup.Count -ne 1) { throw 'Expected one Windows Setup executable' }
Copy-Item $setup[0].FullName (Join-Path $publish 'DeviceStream-Setup.exe')
$full = @(Get-ChildItem $out -File -Filter "*-$version-full.nupkg")
if ($full.Count -ne 1) { throw 'Expected one new full package' }
Copy-Item $full[0].FullName $publish
Get-ChildItem $out -File -Filter "*-$version-delta.nupkg" | Copy-Item -Destination $publish
Copy-Item (Join-Path $out 'releases.win.json') $publish
if (Test-Path (Join-Path $out 'RELEASES')) { Copy-Item (Join-Path $out 'RELEASES') $publish }
