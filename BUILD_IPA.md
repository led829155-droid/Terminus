# Build & Install (unsigned IPA via GitHub Actions)

The `Build IPA` workflow builds `Terminus` and `Demo` for `iphoneos` / `arm64e`,
packs each into an unsigned `.ipa`, and uploads the artifacts.

## Trigger

- Manually: **Actions → Build IPA → Run workflow**
  - `configuration`: `Release` (default) or `Debug`
  - `runner`: `macos-latest` (default)
  - `deployment_target`: blank = auto (needs the iOS 27.0 SDK; falls back to the runner SDK with a warning)
- Automatically on push to `main` touching `sources/`, `src/`, `demo/`, `third_party/`, `resources/`, or the project files.
- On a published release: the IPAs are attached to the release.

## Jobs

| Job | Target | Product |
| --- | --- | --- |
| `Terminus (Release)` | `Terminus.xcodeproj` → `Terminus` | `Terminus-unsigned.ipa` |
| `Demo (Release)` | `demo/Demo.xcodeproj` → `Demo` | `Demo-unsigned.ipa` |

Each job also uploads the raw `.app` bundle.

## What the build does

```
xcodebuild -project <project> -target <target> \
  -configuration Release -sdk iphoneos \
  ARCHS=arm64e ONLY_ACTIVE_ARCH=NO \
  VALIDATE_PRODUCT=NO \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" CODE_SIGN_ENTITLEMENTS="" \
  DEVELOPMENT_TEAM="" PROVISIONING_PROFILE_SPECIFIER="" \
  CONFIGURATION_BUILD_DIR=build/<target> build
```

Then `Payload/<target>.app` is zipped into the `.ipa`. `_CodeSignature`,
`embedded.mobileprovision`, and `SC_Info` are stripped so a re-signer starts clean.

## Install on device

The artifact is unsigned. Install with any of:

- **Sideloadly** (Apple ID / paid cert) — drag the `.ipa`, sign, install.
- **eSign / Esign+** — import the `.ipa`, sign with your cert.
- **TrollStore** (only if the device is on a supported build) — import the `.ipa` directly.
- **Xcode** — drag the `.app` into Devices & Simulators (requires a signing team).

Requirements: an iOS 27.0 – 27.2.1 device from the supported list in
[readme.md](../readme.md#device-support), and `arm64e` (all A12+ devices).

## Optional: sign inside CI

Add these repository secrets and the workflow will produce `*-signed.ipa`:

| Secret | Value |
| --- | --- |
| `BUILD_CERTIFICATE_BASE64` | `base64 -i cert.p12 \| pbcopy` |
| `P12_PASSWORD` | export password of the `.p12` |
| `MOBILEPROVISION_BASE64` | `base64 -i profile.mobileprovision \| pbcopy` |
| `KEYCHAIN_PASSWORD` | any string used for the temporary keychain |

The profile's `Entitlements` are extracted and applied, and the resulting
bundle is verified with `codesign --verify --deep --strict`.

## Local build (macOS, cross-check)

```sh
xcodebuild -project Terminus.xcodeproj -target Terminus \
  -configuration Release -sdk iphoneos ARCHS=arm64e \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO \
  CONFIGURATION_BUILD_DIR=build/Terminus build

mkdir -p pkg/Payload
cp -R build/Terminus/Terminus.app pkg/Payload/
(cd pkg && zip -qry ../Terminus-unsigned.ipa Payload)
```
