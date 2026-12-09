# libdatachannel-unity-runtime

Standalone public **MPL-2.0 §3.2 source mirror and CMake build repository** for patched `libdatachannel v0.25.0` and `libjuice v1.7.6` targeting Unity (using **Hybrid TLS**: static **OpenSSL 3.5.10** on the 6 Desktop/Server targets and static **Mbed TLS 3.6.8 LTS** under `Apache-2.0` on the 9 Mobile/XR/UWP targets, alongside static `usrsctp`, `libsrtp2 v2.8.0`, and `plog v1.1.10`) with universal 15-target OS Root CA trust:

- **Windows Desktop & Editor:** `x86_64`, `x86`, `arm64` (`datachannel.dll` — static **OpenSSL 3.5.10**, LTO, MSVC `/MT`, Windows OS trust engine Root CAs via `CertGetCertificateChain` + `CertVerifyCertificateChainPolicy`)
- **UWP / HoloLens 2:** `x86_64`, `arm64`, `x86` (`datachannel.dll` — static **Mbed TLS 3.6.8 LTS** + Win32/UWP `SRWLOCK` threading via `mbedtls-win32-threading.patch`, WACK-safe `/MD`, zero-config OS trust engine Root CAs via `WindowsApp.lib` `CertGetCertificateChain` + `CertVerifyCertificateChainPolicy` + custom `caCertificatePemFile` support)
- **Linux Desktop, Steam Deck, Server & Editor:** `x86_64`, `arm64` (`libdatachannel.so` — static **OpenSSL 3.5.10**, LTO, `--openssldir=/etc/ssl` on ARM64 + cross-distro Root CA probe)
- **macOS Universal 2 & Editor (Apple Silicon + Intel):** `arm64` + `x86_64` (`libdatachannel.dylib` — static **OpenSSL 3.5.10**, separate-slice LTO + `lipo -create`, ad-hoc `codesign` after `strip -x`, `--openssldir=/private/etc/ssl` + `/etc/ssl/cert.pem` & `/private/etc/ssl/cert.pem` fallback)
- **iOS / tvOS / visionOS:** `arm64` static libraries (`libdatachannel.a`, `__Internal` — static **Mbed TLS 3.6.8 LTS**, native Apple `SecTrust` OS Root CA verification via `Security` + `CoreFoundation` frameworks)
- **Android / Meta Quest / Pico XR:** `arm64-v8a`, `armeabi-v7a`, `x86_64` (`libdatachannel.so` — static **Mbed TLS 3.6.8 LTS**, LTO, 16 KB page-aligned, zero-JNI cached Conscrypt APEX `/apex/com.android.conscrypt/cacerts` OS Root CA verification with `$ANDROID_ROOT/etc/security/cacerts` fallback)

## Licensing & MPL-2.0 Compliance

- Upstream `libdatachannel v0.25.0` and `libjuice v1.7.6` are licensed under the **Mozilla Public License 2.0 (MPL-2.0)**.
- All 7 modifications in `patches/system-root-ca.patch`, `patches/mbedtls-win32-threading.patch`, `patches/peer-stats-c-api.patch`, `patches/ice-restart.patch`, `patches/rtp-packetizer-fixes.patch`, `patches/channel-peek-fix.patch`, and `patches/libjuice-mux-restart.patch` are licensed under the **MPL-2.0** and published openly here in compliance with Section 3.2 of the MPL-2.0.
- `plog v1.1.10` is licensed under the **MIT License**.
- `usrsctp` and `libsrtp2 v2.8.0` are licensed under the **BSD 3-Clause License**.
- **OpenSSL 3 (`v3.5.10`)** (6 Desktop/Server targets) is licensed under the **Apache License 2.0**.
- **Mbed TLS 3.6 LTS (`v3.6.8`)** (9 Mobile/XR/UWP targets) is used under the explicitly elected **Apache License 2.0** (from dual `Apache-2.0 OR GPL-2.0-or-later`).

See [Third-Party Notices.txt](Third-Party%20Notices.txt) for pinned upstream commit SHAs, full attributions, and complete verbatim license texts.

## Building From Source

This repository provides the complete MPL-2.0 patch set (`patches/`), CMake build definitions (`CMakeLists.txt`, `cmake/`), and GitHub Actions build verification workflow (`.github/workflows/build-runtime.yml`) so anyone can audit or self-compile the native `libdatachannel` binaries for any supported target:

1. Clone this repository and fetch upstream `libdatachannel v0.25.0` (with submodules) into `deps/libdatachannel`, or pass `-DDC_UNITY_FETCH_LIBDATACHANNEL=ON` to CMake.
2. Configure and build with `-DDC_UNITY_PATCH_LOCAL_SUBMODULE=ON` (applies all 7 patches in `patches/`), or manually trigger **Build Native Runtime** (`workflow_dispatch`) from the GitHub Actions tab to compile all targets in CI.
