# DeviceStream Windows installation and updates

The managed Windows installer uses the official Velopack native library and CLI,
both pinned to 1.2.161. The package version 0.1.<build> corresponds to the
existing GitHub Actions build number. Updates use the same public GitHub
repository through Velopack's GitHub source.

## Migration

- Install DeviceStream-Setup.exe once. Close the old portable ZIP copy first.
- Do not extract the setup or .nupkg over the old folder. Do not delete your
  existing settings, identity files or downloaded files.
- The old ZIP stays available for compatibility. Only the installed copy uses
  Velopack; its Settings update card identifies the managed updater.
- The installer owns the Desktop and Start Menu shortcuts. Settings and
  identity continue using the original application support directory; files
  downloaded by the app continue using the original Downloads/DeviceStream
  directory. Neither is intentionally moved into the installation directory.
- Windows code signing is not configured yet; unsigned setup may show
  SmartScreen warnings. Do not disable Windows security protections.

## Release pipeline

The Windows job downloads the pinned native C ABI library, runs a packaged
console smoke application using the production bridge, and creates Setup,
full and (when a previous managed release exists) delta packages. The main
release job uploads these with the existing APKs and fallback ZIP. The first
managed release has no previous managed package, so there is no delta for it.
Non-main builds upload artifacts without publishing public releases.

## Verification before merging

The smoke app tests installation, a second version's delta generation,
downloading, re-opening with an empty feed, applying the cached package,
restarting, and retaining data outside the replaced current directory.
Also test the actual DeviceStream Flutter setup and two successive production
releases on Windows, including sharing, viewing, transfers and existing user
settings. The smoke harness is not a substitute for that test.
