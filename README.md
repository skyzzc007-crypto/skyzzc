# FreeRoute VPN

A free, independent Android VPN client built on the community Flutter `sing_box` plugin and sing-box core. It does not modify or bypass any third-party paid VPN app.

## Features
- Android VPNService lifecycle and system VPN permission prompt.
- Import authorized sing-box share links or JSON configurations.
- Optional discovery of public HTTP/SOCKS5 proxy endpoints, latency checks, and automatic selection of responsive candidates.
- ARM64 Android APK build using GitHub Actions.

## Safety
Public proxies are operated by unknown third parties and may log, inspect, or modify traffic. A successful latency test does not establish trust. Never use public proxies for passwords, payments, or sensitive traffic. FreeRoute does not provide a remote server; it only tests and connects to endpoints supplied by public lists or the user.

## Build
Push to `main` to trigger **Build FreeRoute Android APK**. Download the `FreeRoute-Android-APKs` artifact from the completed Actions run. The ARM64 APK is intended for private testing, not Play Store distribution.

Requires Flutter 3.35.7, JDK 17, and Android SDK on a local build machine.
