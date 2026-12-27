# Windows app setup (SEC-13, W5)

Student-only Windows app, packed as an MSIX for the Microsoft Store. Spec: [Windows student app](../superpowers/specs/2026-12-23-windows-app-design.md). Package script: `scripts/windows-package.ps1`. Check script: `scripts/windows-package-check.ps1`. Workflow: `.github/workflows/windows-release.yml`.

## 1. Identities
- **dev** and **staging** are fixed in the script: `Elmenshawy.Math.Dev` and `Elmenshawy.Math.Staging`, display names "Elmenshawy Math Dev" and "Elmenshawy Math Staging". They use the publisher ID Microsoft defines for unsigned packages, so they need no certificate.
- **prod** takes the identity from Partner Center. The script needs `-IdentityName`, `-Publisher` and `-PublisherDisplayName`. The display name is "Elmenshawy Math".

### Data folders
The app keeps its data (Hive, preferences, the WebView2 profile) in `%APPDATA%\Elmenshawy\<ProductName>`. ProductName is set at build time, so builds never share a folder:

| Build | ProductName |
| --- | --- |
| Unpackaged (`flutter run`, `flutter build windows`) | Elmenshawy Math Unpackaged |
| dev package | Elmenshawy Math Dev |
| staging package | Elmenshawy Math Staging |
| prod package | Elmenshawy Math |

This matters because Windows lets a packaged app write to files that already exist in the real `%APPDATA%`: with a shared folder, a running unpackaged build holds the storage lock and the installed app cannot start. `scripts/windows-package.ps1` passes the name through the `ELMENSHAWY_WINDOWS_PRODUCT_NAME` environment variable to `windows/runner/CMakeLists.txt`, and the check script fails if the packaged exe has the wrong one. Do not set the variable yourself.

## 2. Local build and check
Run from the repo root. Local checks use `-SkipRuntimeCheck` (see section 3). Staging:

```powershell
scripts\windows-package.ps1 -Flavor staging -Version 1.0.0 -EnvFile apps/client/env/staging.json
scripts\windows-package-check.ps1 -MsixPath apps\client\build\windows-package\elmenshawy-math-staging-1.0.0.0.msix -IdentityName Elmenshawy.Math.Staging -Publisher 'CN=Elmenshawy, OID.2.25.311729368913984317654407730594956997722=1' -Version 1.0.0 -SkipRuntimeCheck
```

Dev uses `-Flavor dev` and `Elmenshawy.Math.Dev`. The env file is a copy of `env/<flavor>.example.json`. Prod is built on CI only.

## 3. Runtime rule
The video libraries (`mdk.dll`, `ffmpeg-9.dll`) are built with Visual C++ 14.52 or newer, so the package must carry a runtime at least that new. Visual Studio 2022 on this PC has 14.44, so a local package could ship an older runtime. **Release packages are built on CI** (runner `windows-2025-vs2026`, runtime 14.52). Local checks use `-SkipRuntimeCheck`, which prints a warning. CI must never use it.

## 4. Release workflow
- **Prod Store package:** push a tag `windows-vX.Y.Z` (X at least 1). The package version is `X.Y.Z.0`. The workflow stops if the Store identity variables are missing, so a placeholder can never ship.
- **Staging package:** run the workflow by hand on `main`. The version is `1.0.<run>.0`.
- Both builds use obfuscation, send symbols to Sentry, and keep the `.msix`, symbols and obfuscation map as artifacts.

GitHub environment `windows-release` (separate from `android-release`, so this job never sees the Android keystore):
- Variables: `PROD_SUPABASE_URL`, `PROD_PUBLISHABLE_KEY`, `PROD_WEB_APP_URL`. Optional: `PROD_TURNSTILE_SITE_KEY`, `PROD_SENTRY_DSN`, `PROD_POSTHOG_KEY`.
- Variables not set yet: `WINDOWS_IDENTITY_NAME`, `WINDOWS_PUBLISHER`, `WINDOWS_PUBLISHER_DISPLAY_NAME` (from Partner Center, section 6).
- Optional secret: `SENTRY_AUTH_TOKEN` (symbol upload is skipped with a notice if missing).

## 5. Install the staging package on Windows 11
The staging package is unsigned and has no certificate. Open PowerShell as administrator and run:

```powershell
Add-AppxPackage -Path <file> -AllowUnsigned
```

Never trust the test certificate bundled with the `msix` Dart package: its private key is public. Unsigned packages do not install on Windows 10. Use the Store package there.

## 6. First Store upload (owner)
1. Register a free individual developer account at `storedeveloper.microsoft.com`.
2. Reserve the app name "Elmenshawy Math" in Partner Center.
3. Copy the package identity name, publisher and publisher display name from Partner Center into the variables in section 4.
4. Before the first prod package, deploy the prod web app and database with the W4 changes (the `windows` device platform migration must be on the server before a Windows app that sends it is released).
5. Tag `windows-vX.Y.Z`, download the `.msix` artifact, and upload it by hand in Partner Center. Microsoft signs the package.
6. Fill the store listing from `docs/setup/microsoft-store-listing.md`.

## 7. Before public release
- Written confirmation from the author of `fvp` that the use is allowed. The licence is in `third_party/fvp/LICENSE-libmdk.md`. This is required before the public release, not for this PR.
- The Windows 10 and Windows 11 install checks in the spec (W6).
