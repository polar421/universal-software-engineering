---
title: "Windows packaging and distribution"
topic: "platforms/windows/packaging-distribution"
scope: "Turning a Windows build into an installable, signed, updatable product: MSIX, MSI, EXE installers, package managers and Store delivery"
status: researched
last_verified: 2026-12-04
confidence: medium
sources:
  - https://learn.microsoft.com/en-us/windows/msix/
  - https://learn.microsoft.com/en-us/windows/package-manager/
  - https://docs.microsoft.com/en-us/windows/win32/msi/windows-installer-portal
  - https://wixtoolset.org/docs/
  - https://jrsoftware.org/ishelp/
  - https://nsis.sourceforge.io/Docs/
  - https://docs.chocolatey.org/
  - https://scoop.sh/
related:
  - references/platforms/windows/application-frameworks.md
  - references/platforms/windows/windows.md
  - references/engineering/deployment/packaging-and-updates.md
---

# Windows packaging and distribution

A Windows application is not shipped when it compiles. It is shipped when a
standard user can install it without administrator rights (if that is the
promise), launch it from the Start menu, associate its file types, receive
updates, uninstall it cleanly, and do all of that on a machine that has never
seen the build toolchain. The packaging format decides most of those properties
before the first line of installer code is written.

Use this page to choose an installer format, produce and sign it, publish it
through a package manager or the Store, and test upgrades and uninstalls. For
framework-specific runtime dependencies see `windows/application-frameworks.md`;
for cross-platform release strategy see `delivery/packaging-and-updates.md`.

## Contents

- [Choose the format first](#choose-the-format-first)
- [Install scope and identity](#install-scope-and-identity)
- [MSIX](#msix)
- [MSI with WiX](#msi-with-wix)
- [EXE installers: Inno Setup and NSIS](#exe-installers-inno-setup-and-nsis)
- [Portable applications](#portable-applications)
- [Package managers](#package-managers)
- [Code signing](#code-signing)
- [Defender and SmartScreen](#defender-and-smartscreen)
- [Updates and rollback](#updates-and-rollback)
- [Testing the artifact](#testing-the-artifact)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources and further reading](#sources-and-further-reading)

## Choose the format first

| Format | Best for | Per-user install | Auto-update | Services/drivers | Signing |
| --- | --- | --- | --- | --- | --- |
| MSIX | Modern desktop apps, Store, clean uninstall | Yes | App Installer or Store | No (use a separate installer) | Required |
| MSI | Enterprise deployment, Group Policy, services | Yes with configuration | External updater | Yes | Recommended |
| EXE (Inno/NSIS) | Full control over UI, prerequisites, services | Yes | External updater | Yes | Recommended |
| Portable ZIP | Utilities, no-install scenarios | Yes | Manual | No | Optional |
| Store MSIX | Consumer distribution, billing, discovery | Yes | Store-managed | No | Store signs |

The decision is usually forced by three questions:

1. **Must it install a service, driver, shell extension or certificate?** MSIX
   cannot install a Windows service or driver by itself. Use MSI or an EXE
   installer, or ship a packaged app plus a separate privileged installer.
2. **Must it update itself without the Store?** MSIX can, through an
   `.appinstaller` file; EXE installers need an updater component; MSI needs an
   external mechanism.
3. **Must a standard user install it?** MSIX, per-user MSI and Inno Setup with
   `PrivilegesRequired=lowest` can. A per-machine MSI will prompt for elevation.

Do not ship both an MSI and an MSIX for the same product unless you have a
specific reason; two identities create two upgrade paths and two sets of
uninstall leftovers.

## Install scope and identity

| Property | Per-user | Per-machine |
| --- | --- | --- |
| Install directory | `%LOCALAPPDATA%\Programs\<App>` | `%ProgramFiles%\<App>` |
| Registry | `HKCU\Software\<Vendor>` | `HKLM\SOFTWARE\<Vendor>` |
| File associations | `HKCU\Software\Classes` | `HKLM\SOFTWARE\Classes` |
| Elevation | None | UAC prompt |
| Other users | Not installed for them | Available to all |
| Update rights | User can update | Installer needs elevation |

Choose per-user for consumer utilities and developer tools; choose per-machine
for services, shared hardware, and enterprise-managed software. Mixing the two —
writing `HKLM` from a per-user install — lands in UAC virtualisation and produces
settings that appear to save but never load.

Every product needs a stable identity:

- **Product name and manufacturer** for Add/Remove Programs.
- **Upgrade code / package family name** that never changes between versions.
- **Version** that is monotonic and comparable. MSIX requires a four-part
  numeric version (`1.0.0.0`); MSI requires `x.y.z` with a new ProductCode per
  major upgrade, or a consistent UpgradeCode for minor upgrades.
- **Application User Model ID (AUMID)** for notifications and taskbar identity,
  especially for unpackaged apps.

## MSIX

MSIX is the modern Windows package format: a ZIP-based container with a signed
manifest, clean install and uninstall, container-aware registry and filesystem
redirection, and optional package identity. It is required for Store
distribution and is the best default for new consumer desktop apps.

### Manifest

```xml
<?xml version="1.0" encoding="utf-8"?>
<Package
    xmlns="http://schemas.microsoft.com/appx/manifest/foundation/windows10"
    xmlns:uap="http://schemas.microsoft.com/appx/manifest/uap/windows10"
    xmlns:rescap="http://schemas.microsoft.com/appx/manifest/foundation/windows10/restrictedcapabilities"
    IgnorableNamespaces="uap rescap">
  <Identity Name="Example.MyApp"
            Publisher="CN=Example Corp, O=Example Corp, C=US"
            Version="1.0.0.0"
            ProcessorArchitecture="x64" />
  <Properties>
    <DisplayName>MyApp</DisplayName>
    <PublisherDisplayName>Example Corp</PublisherDisplayName>
    <Logo>Assets\StoreLogo.png</Logo>
  </Properties>
  <Dependencies>
    <TargetDeviceFamily Name="Windows.Desktop"
                        MinVersion="10.0.17763.0"
                        MaxVersionTested="10.0.22621.0" />
  </Dependencies>
  <Resources>
    <Resource Language="en-us" />
  </Resources>
  <Applications>
    <Application Id="App" Executable="MyApp.exe"
                 EntryPoint="Windows.FullTrustApplication">
      <uap:VisualElements
          DisplayName="MyApp"
          Description="Example desktop application"
          BackgroundColor="transparent"
          Square150x150Logo="Assets\Square150x150Logo.png"
          Square44x44Logo="Assets\Square44x44Logo.png" />
    </Application>
  </Applications>
  <Capabilities>
    <rescap:Capability Name="runFullTrust" />
  </Capabilities>
</Package>
```

Facts that cause most MSIX failures:

- **`Publisher` must exactly match the signing certificate subject.** A mismatch
  fails installation even with a valid signature.
- **`Name` is the package identity**, not the display name. Changing it makes a
  new product; upgrades will not apply.
- **`Version` must be four numeric parts and higher than the installed version.**
  Downgrades are refused.
- **`runFullTrust` is a restricted capability** needed by desktop apps that use
  the full Win32 surface. Store submission requires justification.
- **Architecture matters.** Ship separate x64/arm64 packages or a bundle; an
  x64 package will not install on Windows on ARM unless emulation is supported
  for the package type.

### Build, sign and install

```powershell
# Stage the app: exe, DLLs, assets, manifest, and a 1x1 px Assets\*.png set
MakeAppx.exe pack /d .\stage /p .\MyApp-1.0.0-x64.msix /o

# Sign (certificate must be trusted on the test machine for local install)
signtool sign /fd SHA256 /a /f .\dev-cert.pfx /p $env:PFX_PASSWORD `
  /tr http://timestamp.digicert.com /td SHA256 .\MyApp-1.0.0-x64.msix

# Install and inspect
Add-AppxPackage -Path .\MyApp-1.0.0-x64.msix
Get-AppxPackage -Name Example.MyApp | Select-Object Name, Version, InstallLocation
```

`MakeAppx.exe` and `signtool.exe` come with the Windows SDK. For CI, use a
certificate stored in a secret store or a hardware-backed signing service; never
commit a `.pfx` or its password.

A bundle combines architectures:

```powershell
MakeAppx.exe bundle /d .\bundle /p .\MyApp-1.0.0.msixbundle /o
```

The bundle directory contains one `.msix` per architecture and a
`BundleManifest.xml`.

### MSIX limits

- No Windows services, drivers, or machine-wide COM registration. A packaged app
  can communicate with a service installed by another mechanism.
- Filesystem and registry writes are virtualised per package. An app that expects
  to edit a shared configuration file will not see the edit from another process.
- Some shell extensions require a *sparse package* plus a traditional installer;
  this is advanced and should be a deliberate decision.
- MSIX apps run with package identity; code that assumes a normal install path
  may need adjustment.

## MSI with WiX

MSI is the enterprise standard: silent install, Group Policy deployment,
repair, and transform files. WiX is the maintained open-source toolchain for
building MSI packages from XML.

```bash
dotnet tool install --global wix
wix build Package.wxs -d PublishDir=.\publish -o .\MyApp-1.0.0.msi
```

```xml
<Wix xmlns="http://wixtoolset.org/schemas/v4/wxs">
  <Package Name="MyApp"
           Manufacturer="Example Corp"
           Version="1.0.0"
           UpgradeCode="8f6f0f2e-6a1b-4c2d-9e3f-1a2b3c4d5e6f">
    <MajorUpgrade DowngradeErrorMessage="A newer version of MyApp is installed." />
    <MediaTemplate EmbedCab="yes" />

    <StandardDirectory Id="ProgramFiles64Folder">
      <Directory Id="INSTALLFOLDER" Name="MyApp" />
    </StandardDirectory>

    <Feature Id="Main" Title="MyApp" Level="1">
      <ComponentGroupRef Id="AppFiles" />
    </Feature>
  </Package>

  <Fragment>
    <ComponentGroup Id="AppFiles" Directory="INSTALLFOLDER">
      <Component Guid="*">
        <File Source="$(var.PublishDir)\MyApp.exe" KeyPath="yes" />
      </Component>
      <Component Guid="*">
        <File Source="$(var.PublishDir)\MyApp.dll" />
      </Component>
    </ComponentGroup>
  </Fragment>
</Wix>
```

The example GUID is a sample; generate one with
`[guid]::NewGuid().ToString()` and keep it for the life of the product. WiX
validates the package during the build with ICE checks; do not suppress those
warnings to get a green pipeline. Test the MSI with:

```powershell
msiexec.exe /i .\MyApp-1.0.0.msi /qn /l*v .\install.log
msiexec.exe /x .\MyApp-1.0.0.msi /qn /l*v .\uninstall.log
```

`/qn` is silent, `/qb` shows a basic UI, `/l*v` writes a verbose log. Exit code
`0` is success, `3010` means success with a required reboot, `1603` is a generic
failure whose cause is in the log, and `1618` means another installation is
already running.

For per-user MSI installs, set `ALLUSERS=2` and `MSIINSTALLPERUSER=1` in the
Property table and install under `LocalAppDataFolder`. Test as a standard user;
many "per-user" MSIs still write to `Program Files` and silently elevate.

## EXE installers: Inno Setup and NSIS

EXE installers give complete control: custom UI, prerequisite installation,
services, file associations and uninstall behaviour. The cost is that you own the
correctness of all of it.

### Inno Setup

```ini
; setup.iss — compile with: iscc setup.iss
[Setup]
AppId={{8F6F0F2E-6A1B-4C2D-9E3F-1A2B3C4D5E6F}
AppName=MyApp
AppVersion=1.0.0
AppPublisher=Example Corp
DefaultDirName={autopf}\MyApp
DefaultGroupName=MyApp
OutputBaseFilename=MyApp-1.0.0-setup
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
UninstallDisplayIcon={app}\MyApp.exe
SignTool=mysign
SignedUninstaller=yes

[Files]
Source: "publish\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion

[Icons]
Name: "{autoprograms}\MyApp"; Filename: "{app}\MyApp.exe"
Name: "{autodesktop}\MyApp"; Filename: "{app}\MyApp.exe"; Tasks: desktopicon

[Tasks]
Name: desktopicon; Description: "Create a desktop shortcut"; Flags: unchecked

[Run]
Filename: "{app}\MyApp.exe"; Description: "Launch MyApp"; Flags: nowait postinstall skipifsilent
```

`ArchitecturesAllowed=x64compatible` requires Inno Setup 6.3 or later; older
versions use `x64`. `PrivilegesRequired=lowest` plus
`PrivilegesRequiredOverridesAllowed=dialog` lets the user choose per-user or
per-machine, which also means you must handle both data locations correctly.

Sign both the installer and the generated uninstaller. `SignedUninstaller=yes`
with a configured `SignTool` signs the uninstaller that Inno generates at install
time; an unsigned uninstaller is a common source of SmartScreen warnings later.

### NSIS

```nsis
; installer.nsi — compile with: makensis installer.nsi
Unicode true
Name "MyApp"
OutFile "MyApp-1.0.0-setup.exe"
InstallDir "$PROGRAMFILES64\MyApp"
InstallDirRegKey HKLM "Software\MyApp" "InstallDir"
RequestExecutionLevel admin
ShowInstDetails show
ShowUninstDetails show

Page directory
Page components
Page instfiles

Section "MyApp (required)" SecMain
  SectionIn RO
  SetOutPath "$INSTDIR"
  File /r "publish\*.*"
  WriteUninstaller "$INSTDIR\uninstall.exe"
  WriteRegStr HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\MyApp" \
    "DisplayName" "MyApp"
  WriteRegStr HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\MyApp" \
    "DisplayVersion" "1.0.0"
  WriteRegStr HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\MyApp" \
    "UninstallString" '"$INSTDIR\uninstall.exe"'
  CreateShortcut "$SMPROGRAMS\MyApp.lnk" "$INSTDIR\MyApp.exe"
SectionEnd

Section "Uninstall"
  Delete "$SMPROGRAMS\MyApp.lnk"
  RMDir /r "$INSTDIR"
  DeleteRegKey HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\MyApp"
  DeleteRegKey HKLM "Software\MyApp"
SectionEnd
```

NSIS is small and fast but has no built-in prerequisite handling, no repair
mode and a more error-prone scripting model. Use `RequestExecutionLevel user`
for per-user installs, and never assume `$PROGRAMFILES64` is writable without
elevation.

## Portable applications

A portable build is a directory that runs without installation. Rules:

- Keep all state beside the executable, or explicitly in `%LOCALAPPDATA%` when
  the medium is read-only. Document which.
- Do not write to `HKLM` or `%ProgramFiles%`.
- Ship native dependencies (VC++ runtime, WebView2 bootstrapper if needed) or
  state the prerequisite.
- A single-file .NET publish extracts native libraries to a temp directory at
  startup; plugins that resolve paths relative to the executable break. Test the
  published single-file artifact, not the framework-dependent build.
- Provide a ZIP, not a self-extracting EXE, unless you need an install step.
- Portable does not mean zero-footprint: Windows may still create caches,
  crash dumps and recent-file entries.

## Package managers

### winget

winget manifests are YAML, usually three files: version, installer and locale.
A minimal installer manifest:

```yaml
# Example.MyApp.installer.yaml
PackageIdentifier: Example.MyApp
PackageVersion: 1.0.0
InstallerType: inno
Scope: machine
InstallModes:
  - interactive
  - silent
  - silentWithProgress
Installers:
  - Architecture: x64
    InstallerUrl: https://downloads.example.com/MyApp-1.0.0-setup.exe
    InstallerSha256: <output of Get-FileHash -Algorithm SHA256>
    InstallerSwitches:
      Silent: /VERYSILENT /SUPPRESSMSGBOXES /NORESTART
      SilentWithProgress: /SILENT /SUPPRESSMSGBOXES /NORESTART
ManifestType: installer
ManifestVersion: 1.6.0
```

```powershell
winget validate --manifest .\manifests\e\Example\MyApp\1.0.0
winget install --manifest .\manifests\e\Example\MyApp\1.0.0
winget list MyApp
```

Submit new manifests to the `microsoft/winget-pkgs` repository through a pull
request. The hash must match the published binary exactly; re-uploading a file
without changing the version breaks installs.

### Chocolatey

Chocolatey packages are NuGet packages with an install script.

```xml
<!-- myapp.nuspec -->
<?xml version="1.0"?>
<package xmlns="http://schemas.microsoft.com/packaging/2015/06/nuspec.xsd">
  <metadata>
    <id>myapp</id>
    <version>1.0.0</version>
    <title>MyApp</title>
    <authors>Example Corp</authors>
    <description>Example desktop application.</description>
    <dependencies>
      <dependency id="chocolatey-core.extension" version="1.4.0" />
    </dependencies>
  </metadata>
  <files>
    <file src="tools\**" target="tools" />
  </files>
</package>
```

```powershell
# tools/chocolateyInstall.ps1
$ErrorActionPreference = 'Stop'
Install-ChocolateyPackage `
  -PackageName 'myapp' `
  -FileType 'exe' `
  -SilentArgs '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART' `
  -Url64bit 'https://downloads.example.com/MyApp-1.0.0-setup.exe' `
  -Checksum64 '<sha256>' `
  -ChecksumType64 'sha256'
```

```powershell
choco pack
choco push myapp.1.0.0.nupkg --source https://push.chocolatey.org/
```

Chocolatey runs with administrative rights by default. Do not use it as the
distribution channel for a per-user app without understanding that.

### Scoop

Scoop targets per-user, portable-style installs without elevation. A manifest is
JSON:

```json
{
  "version": "1.0.0",
  "description": "Example desktop application",
  "homepage": "https://example.com",
  "license": "MIT",
  "url": "https://downloads.example.com/MyApp-1.0.0.zip",
  "hash": "sha256:<output of Get-FileHash -Algorithm SHA256>",
  "bin": "MyApp.exe",
  "shortcuts": [["MyApp.exe", "MyApp"]],
  "checkver": { "url": "https://example.com/download", "regex": "MyApp-([\\d.]+)\\.zip" },
  "autoupdate": { "url": "https://downloads.example.com/MyApp-$version.zip" }
}
```

Scoop is a good fit for developer tools and utilities; it is not designed for
services or machine-wide installs.

## Code signing

Authenticode signing is what lets Windows verify who produced a binary and
whether it changed after signing. Unsigned binaries trigger SmartScreen warnings
and are more likely to be quarantined by endpoint protection.

```powershell
# Sign with a certificate file (CI secret), SHA-256, timestamped
signtool sign /fd SHA256 /f .\cert.pfx /p $env:CERT_PASSWORD `
  /tr http://timestamp.digicert.com /td SHA256 .\MyApp.exe

# Prefer a certificate from the store or a hardware token in local builds
signtool sign /fd SHA256 /a /tr http://timestamp.digicert.com /td SHA256 .\MyApp.exe

# Verify as the OS would
signtool verify /pa /v .\MyApp.exe
Get-AuthenticodeSignature .\MyApp.exe | Format-List Status, SignerCertificate
```

Rules:

- Always timestamp. Without a timestamp, signatures become invalid when the
  certificate expires, even for binaries shipped years earlier.
- Sign every executable and installer, including uninstallers and updater
  helpers. A signed app with an unsigned updater is a supply-chain hole.
- Store private keys in a hardware token, HSM or managed signing service. A
  `.pfx` in a repository or build log is compromised.
- Certificate type (OV vs EV) affects vetting and reputation; it does not
  guarantee SmartScreen trust. Reputation accrues per certificate and per
  binary over time.
- Managed options such as Azure Trusted Signing can remove the hardware token
  from CI; check current eligibility and pricing before designing around them.

## Defender and SmartScreen

- **SmartScreen** warns on unsigned or low-reputation binaries. Signing,
  consistent publisher identity and download volume build reputation. There is
  no supported way to "disable" it for users.
- **Microsoft Defender** may flag installers that pack, obfuscate, drop scripts
  or write to sensitive locations. False positives are common for new installers
  with low prevalence.
- Submit builds for analysis before release through the Microsoft Security
  Intelligence file submission portal, and monitor for detections after release.
- Avoid packers and self-extracting droppers unless necessary; they are
  indistinguishable from malware heuristics. Ship a normal signed installer.

## Updates and rollback

| Mechanism | Works with | Notes |
| --- | --- | --- |
| MSIX `.appinstaller` | MSIX | Declarative update URI, check on launch or schedule |
| Store | MSIX via Partner Center | Store handles delivery and rollout |
| Built-in updater (Squirrel, electron-updater, Tauri updater) | EXE apps | You own signature verification, staging and rollback |
| winget/Chocolatey/Scoop | Their packages | Update command is user- or admin-initiated |
| MSI patch or major upgrade | MSI | Requires a new package and upgrade logic |

Non-negotiable update rules:

1. Verify the signature of the downloaded update before executing it.
2. Serve updates over HTTPS and pin the expected publisher identity.
3. Never replace a running executable in place; use a helper that waits for exit
   and swaps files, or let MSIX handle it.
4. Keep the previous installer available so a failed rollout can be reversed.
5. Roll out in stages and watch crash and install-failure telemetry.
6. Make the version monotonic; reject downgrades unless explicitly supported.
7. Test the update path from the *previous shipped version*, not only from a
   clean install.

An MSIX `.appinstaller` file declares the update source:

```xml
<AppInstaller Uri="https://downloads.example.com/MyApp.appinstaller"
             Version="1.0.0.0"
             xmlns="http://schemas.microsoft.com/appx/appinstaller/2018">
  <MainPackage Name="Example.MyApp"
               Version="1.0.0.0"
               Publisher="CN=Example Corp, O=Example Corp, C=US"
               Uri="https://downloads.example.com/MyApp-1.0.0-x64.msix"
               ProcessorArchitecture="x64" />
  <UpdateSettings>
    <OnLaunch HoursBetweenUpdateChecks="24" />
  </UpdateSettings>
</AppInstaller>
```

## Testing the artifact

Test the built artifact, not the build tree, in this order:

1. **Clean VM per supported Windows version** (Windows 10 22H2, Windows 11
   current, Server Core if supported). No SDK, no Visual Studio, no prior app.
2. **Standard user** install and launch; repeat as administrator.
3. **Install → launch → use the main flow → close → reopen.**
4. **Upgrade from the previous release** and confirm settings survive.
5. **Repair** (MSI) and **reset** (MSIX) where applicable.
6. **Uninstall** and check `%ProgramFiles%`, `%LOCALAPPDATA%`, `%ProgramData%`,
   services, scheduled tasks, firewall rules and file associations.
7. **Non-ASCII install path** and a long path (>260 characters).
8. **No network** at first launch; the app should not hang.
9. **Defender enabled**, with the released binary, not a debug build.
10. **Accessibility**: Narrator, keyboard-only navigation, 150% scaling.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| MSIX install fails with a publisher mismatch | Certificate subject differs from manifest `Publisher` | Re-sign with the matching certificate; keep the subject stable |
| MSIX refuses to install over the old version | Same or lower four-part version | Increment the version; remove the test package |
| "This app can't run on your PC" | Architecture mismatch | Ship x64/arm64 bundles or the correct package |
| SmartScreen: "Windows protected your PC" | Unsigned or new publisher | Sign, timestamp, build reputation, submit for review |
| MSI exits 1603 | Generic failure; real cause in the log | Read the `/l*v` log, check permissions and custom actions |
| MSI exits 1618 | Another install in progress | Wait or retry; do not kill the Windows Installer service |
| Per-user install settings vanish | Wrote to `HKLM` or `Program Files` | Write `HKCU`/`%LOCALAPPDATA%`, test as standard user |
| Uninstall leaves a service running | Service not stopped/removed | Stop and delete the service in the uninstall sequence |
| winget reports a hash mismatch | Binary re-uploaded without a version bump | Publish an immutable versioned URL and correct hash |
| App fails only after install | Missing VC++ runtime, WebView2 or data files | Declare prerequisites, test on a clean VM |
| Update installs but old version launches | Two install locations/identities | Uninstall the old product, fix the upgrade code/package name |
| Antivirus deletes the installer | Heuristic false positive | Sign, avoid packers, submit to Microsoft |

## Verification

```powershell
# Identity and signature
Get-AuthenticodeSignature .\MyApp-1.0.0-setup.exe |
  Format-List Status, StatusMessage, SignerCertificate
signtool verify /pa /v .\MyApp-1.0.0-setup.exe

# Installed package
Get-AppxPackage -Name Example.MyApp | Format-List Name, Version, InstallLocation
winget list MyApp

# Uninstall entries
Get-ChildItem 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall',
              'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall' |
  ForEach-Object { Get-ItemProperty $_.PSPath } |
  Where-Object DisplayName -like '*MyApp*' |
  Select-Object DisplayName, DisplayVersion, InstallLocation

# Install log
msiexec.exe /i .\MyApp-1.0.0.msi /qn /l*v .\install.log
Select-String -Path .\install.log -Pattern 'Return value 3','Error' -Context 3,3
```

A build is distributable when the signed artifact installs, launches, updates and
uninstalls on a clean machine under the intended account. Producing an installer
is not the same as verifying one.

## Sources and further reading

- Microsoft Learn, *MSIX documentation*: https://learn.microsoft.com/en-us/windows/msix/
- Microsoft Learn, *Windows Package Manager (winget)*: https://learn.microsoft.com/en-us/windows/package-manager/
- Microsoft Learn, *Windows Installer*: https://docs.microsoft.com/en-us/windows/win32/msi/windows-installer-portal
- WiX Toolset documentation: https://wixtoolset.org/docs/
- Inno Setup help: https://jrsoftware.org/ishelp/
- NSIS documentation: https://nsis.sourceforge.io/Docs/
- Chocolatey documentation: https://docs.chocolatey.org/
- Scoop: https://scoop.sh/

## Related

- `windows/application-frameworks.md` — runtime prerequisites (WebView2, Windows
  App SDK, .NET) created by each framework.
- `operating-systems/windows.md` — services, registry and ACLs that installers
  manipulate.
- `delivery/packaging-and-updates.md` — versioning, channels and rollout policy
  across platforms.
