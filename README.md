# libdatachannel-unity-runtime

Public MPL-2.0 source patches and GitHub Actions release pipeline building precompiled native `libdatachannel` binaries (statically linking OpenSSL 3, `libjuice`, `usrsctp`, `libsrtp2`, and `plog`) for all 15 Unity native platform targets:

- **Windows Desktop & Editor:** `x86_64`, `x86`, `arm64` (`datachannel.dll`)
- **UWP / HoloLens 2:** `x86_64`, `arm64`, `x86` (`datachannel.dll`)
- **Linux Desktop, Server & Editor:** `x86_64`, `arm64` (`libdatachannel.so`)
- **macOS Universal 2 & Editor:** `arm64` + `x86_64` (`libdatachannel.dylib`)
- **iOS / tvOS / visionOS:** `arm64` static libraries (`libdatachannel.a`, `__Internal`)
- **Android / Meta Quest / Pico XR:** `arm64-v8a`, `armeabi-v7a`, `x86_64` (`libdatachannel.so`, 16 KB page-aligned)

## Licensing & MPL-2.0 Compliance

- Upstream `libdatachannel`, `libjuice`, and `plog` are licensed under the **Mozilla Public License 2.0 (MPL-2.0)**.
- Modifications in `patches/windows-root-ca.patch` and `patches/peer-stats-c-api.patch` are licensed under the **MPL-2.0** and published openly here in compliance with Section 3.2 of the MPL-2.0.
- `usrsctp` and `libsrtp2` are licensed under the **BSD 3-Clause License**.
- **OpenSSL 3** is licensed under the **Apache License 2.0**.

See [Third-Party Notices.txt](Third-Party%20Notices.txt) for full attributions and upstream links.

## Release Archives

Each GitHub Release publishes per-platform `.zip` archives (plus a combined `datachannel-runtime-all.zip` and `checksums.sha256`). Every archive contains **only** compiled native shared/static libraries (`.dll`, `.so`, `.dylib`, `.a`) and plain-text license/notice files—never any executables.

## Building & Publishing a Release

1. Push a tag matching `v*` (for example `v0.25.0-dcunity.1`), or manually trigger **Build & Release Runtime** from the Actions tab.
2. When the workflow finishes, copy the SHA-256 hashes from the release's `checksums.sha256` file into `DataChannelRuntimeManifest.cs` in your Unity package and set `RequirePinnedSha256 = true`.
