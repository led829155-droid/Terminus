# Build & Install (unsigned IPA via GitHub Actions)

The `Build IPA` workflow builds `Terminus` and `Demo` for `iphoneos` / `arm64e`
and packs each into an unsigned `.ipa`.

## Why Xcode 27 is no longer required

Upstream pinned the iOS 27 ABI with SDK-provided values:

```c
_Static_assert(sizeof(vm_statistics64_data_t) == 0x1a0, ...);
_Static_assert(HOST_VM_INFO64_COUNT == 0x68, ...);
```

`macos-latest` ships the iPhoneOS 26.5 SDK, where `HOST_VM_INFO64_COUNT` is 62.
Because the code declares `uint32_t words[HOST_VM_INFO64_COUNT]`, building with
that SDK produced a 62-word buffer while the iOS 27 kernel writes 104 words.

The layout is now pinned in source instead of inherited from the SDK:

```c
#define TERMINUS_VM_INFO64_COUNT 0x68
#define TERMINUS_VM_INFO64_BYTES 0x1a0
typedef uint32_t terminus_vm_statistics64_t[TERMINUS_VM_INFO64_COUNT];
_Static_assert(sizeof(terminus_vm_statistics64_t) == TERMINUS_VM_INFO64_BYTES, ...);
```

Every `host_statistics64` call site uses this type and count, so the buffer is
the correct size regardless of the compiling SDK. Any Xcode that emits arm64e
for `iphoneos` works.

## Trigger

- **Actions → Build IPA → Run workflow**
  - `configuration`: `Release` (default) or `Debug`
  - `runner`: `macos-latest` (default, largest pool) / `xcode-27` (native iOS 27 SDK) / `xcode-27-xlarge` (paid minutes)
  - `targets`: space separated, default `Terminus Demo`
- On push to `main` touching `sources/`, `src/`, `demo/`, `third_party/`, `resources/`, or the project files.
- On a published release: IPAs are attached to the release.

## Steps

1. **Checkout**
2. **Select Xcode** — enumerates `/Applications/Xcode*.app`, queries each
   `iphoneos` SDK version, prefers an exact `27.0`, else the highest iOS 26+.
   Deployment target = `min(27.0, installed SDK)`.
3. **Build unsigned IPAs** — one `xcodebuild` per target:

```
xcodebuild -project <project> -target <target> \
  -configuration Release -sdk iphoneos \
  ARCHS=arm64e ONLY_ACTIVE_ARCH=NO \
  VALIDATE_PRODUCT=NO \
  IPHONEOS_DEPLOYMENT_TARGET=<min(27.0, sdk)> \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" CODE_SIGN_ENTITLEMENTS="" \
  DEVELOPMENT_TEAM="" PROVISIONING_PROFILE_SPECIFIER="" \
  CONFIGURATION_BUILD_DIR=build/<target> build
```

4. `Payload/<target>.app` → `zip` → `dist/<target>-unsigned.ipa`.
   `_CodeSignature`, `embedded.mobileprovision`, `SC_Info` are stripped so a
   re-signer starts clean.
5. Upload artifacts `ipa` and `app-bundles`.

## Artifacts

| Name | Contents |
| --- | --- |
| `ipa` | `Terminus-unsigned.ipa`, `Demo-unsigned.ipa` (+ `*-signed.ipa` when secrets are set) |
| `app-bundles` | `Terminus.app`, `Demo.app` |

## Install on device

The IPA is unsigned. Use one of:

- **Sideloadly** (Apple ID or paid cert) — drag the `.ipa`, sign, install.
- **eSign / ESign+** — import the `.ipa`, sign with your cert.
- **TrollStore** — only on builds the device supports; import directly.
- **Xcode** — drag the `.app` into Devices & Simulators (needs a signing team).

Requirements: an iOS 27.0 – 27.2.1 device from the list in
[readme.md](readme.md#device-support), and `arm64e` (all A12+).

## Optional: sign inside CI

Add these repository secrets and the workflow also emits `*-signed.ipa`:

| Secret | Value |
| --- | --- |
| `BUILD_CERTIFICATE_BASE64` | `base64 -i cert.p12 \| pbcopy` |
| `P12_PASSWORD` | export password of the `.p12` |
| `MOBILEPROVISION_BASE64` | `base64 -i profile.mobileprovision \| pbcopy` |
| `KEYCHAIN_PASSWORD` | any string for the temporary keychain |

The profile's `Entitlements` are extracted and applied, then the bundle is
verified with `codesign --verify --deep --strict`.

## Local build

```sh
./tools/build_ipa.sh all Release
# -> dist/Terminus-unsigned.ipa, dist/Demo-unsigned.ipa
```

The script refuses to run when no iOS 26+ SDK is present, and prints the SDK it
selected.

## Runner capacity

GitHub-hosted macOS arm64 runners are capacity-limited and jobs can sit in
`queued` for a long time. Verified with `runner-smoke.yml`: a `ubuntu-latest`
job with one `echo` started in 14 seconds while a `macos-latest` job running
only `sw_vers` stayed queued past 15 minutes on the same account.

Options when the pool is saturated:

1. Wait — low-traffic hours usually drain the queue.
2. `xcode-27-xlarge` — larger runner, needs a spending limit on the account.
3. `build-ipa-selfhosted.yml` — register your own Mac with labels
   `self-hosted, macos, xcode27`; builds in about 4 minutes, no queue.

Self-hosted registration, once per Mac:

```sh
mkdir actions-runner && cd actions-runner
curl -o runner.tar.gz -L https://github.com/actions/runner/releases/latest/download/actions-runner-osx-arm64.tar.gz
tar xzf runner.tar.gz
./config.sh --url https://github.com/led829155-droid/Terminus \
            --token <RUNNER_TOKEN> --labels self-hosted,macos,xcode27 --unattended
./run.sh
```

`RUNNER_TOKEN` comes from **Settings → Actions → Runners → New self-hosted runner**.
