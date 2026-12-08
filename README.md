# 1VPN App
The 1VPN app changes your IP address by routing your devices' internet traffic through one of our secure servers. 1VPN can be used to bypass internet censorship, access region-restricted content, prevent ISPs and network administrators from knowing which websites you visit, and protect against IP address-based tracking.

## Downloads

**Google Play:** https://play.google.com/store/apps/details?id=com.one.vpnapp

**Direct Download (APK):** https://github.com/1vpn/app/releases/latest

## Manual Installation

1. On your phone, download the APK from https://github.com/1vpn/app/releases/latest
2. Open the Files app (or tap the download notification) and tap the APK.
3. If asked, tap Settings and turn on Allow from this source, then go back.
4. Tap Install.
5. If Play Protect shows a warning, tap More details, then Install anyway.
6. Tap Open, or find 1VPN in your app drawer.

## Verify the APK

The Google Play app signing certificate signs the APK on the Releases page. Its SHA-256 fingerprint is:

`52bc12d2143f8046670da810a147efcf2327aa9a42602227d4a03cc59d5c4069`

Check it with `apksigner verify --print-certs 1vpn-<version>-<build>.apk` before you install. Each release also lists the SHA-256 of the APK and of the bundle in `SHA256SUMS`.

## Obtainium

To install and update from the Releases page with [Obtainium](https://obtainium.imranr.dev/), add `https://github.com/1vpn/app` as the app source.

## Local Build

[docs/onevpn/building.md](docs/onevpn/building.md) has the full steps. In short:

1. Install [mise](https://mise.jdx.dev/) and run `mise install`. `mise.toml` pins Flutter. The
   build also needs the Android SDK and JDK 17.
2. Stage the two native inputs. Neither is committed. `tool/pins.env` pins both.
   - `android/app/libs/libXray.aar`: release builds use the aar published as the prerelease
     `libxray-<first 7 characters of LIBXRAY_SHA>` on the Releases page of the project's
     repository, built from the pinned [libXray](https://github.com/XTLS/libXray) and Xray-core
     commits. `tool/build.sh` checks that aar against its SHA-256 pin.
     [building.md](docs/onevpn/building.md#2-the-libxray-aar)
     names the published aar and covers a source build with `--unpinned-core`.
   - `assets/dat/geoip.dat` and `assets/dat/geosite.dat`: the `geoip.dat` asset of the
     [v2fly/geoip](https://github.com/v2fly/geoip) release `GEOIP_RELEASE`, and the `dlc.dat`
     asset of the [v2fly/domain-list-community](https://github.com/v2fly/domain-list-community)
     release `GEOSITE_RELEASE`, saved as `geosite.dat`.
   - Check the two geodata files against their SHA-256 pins.
3. Optionally, create `env/local.json`, a JSON object of the defines below, for an app build.
4. Run `mise exec -- tool/build.sh --apk`. With an aar built from source, run
   `mise exec -- tool/build.sh --apk --unpinned-core`. The debug APK lands in
   `build/app/outputs/flutter-apk/app-debug.apk`.

### Build-time defines

`tool/build.sh --apk` passes `env/local.json` to Flutter when the file exists.
The file is not part of this tree. It holds credentials, so never commit it.
`tool/build.sh --test` never reads it and runs without it.

| Define | Holds |
|---|---|
| `ONEVPN_UUID`, `ONEVPN_PBK`, `ONEVPN_SID` | The connection credentials for the free locations |
| `ONEVPN_FREE_NODES` | The free locations: `env/free-nodes.json` in base64 on one line, which `tool/build.sh` encodes. Empty, the picker lists no free city |
| `ONEVPN_FAILOVER_DOMAINS` | The domains the app reaches the service on: bare hostnames separated by commas, in priority order. Empty, the app reaches no account server and no connection completes |
| `ONEVPN_RC_SDK_KEY` | The store SDK key for in-app purchases |
| `ONEVPN_FAKE_PURCHASES` | `true` runs the paywall against a local fake store |
| `ONEVPN_ADMOB_APP_ID_ANDROID`, `ONEVPN_ADMOB_INTERSTITIAL_ANDROID` | The AdMob app and interstitial ids. Empty, the build takes Google's test ids |

An empty define builds and runs. With the three connection defines empty, no free location
connects. With no store key, the paywall shows placeholder pricing. With no failover domains, sign-in
and every account call report that the server could not be reached. No connection completes
either, because no probe answers. A failover list that is not bare hostnames separated by commas
fails every app build.

### Release bundle

`tool/build.sh --aab` builds the release bundle. It takes the defines from the environment, not
from `env/local.json`. It needs your own store key and connection credentials, and it refuses an
empty or test store key. It refuses an empty failover list. The bundle is unsigned. Signing it needs
your own upload key.

## Layout

| Path | Holds |
|---|---|
| `lib/` | The Dart app. `lib/onevpn/` and `lib/main_1vpn.dart` are the fork's code |
| `test/` | The test suite. `test/onevpn/` covers the fork's code |
| `android/` | The Android platform tree and the VPN service |
| `assets/` | Icons, region data and the staged geodata |
| `pigeon/`, `c/` | Platform channel and native interface definitions |
| `tool/` | The build script, the pins and the code generators |
| `docs/onevpn/` | The build guide |
| `.github/` | The CI workflows |

## Licence and attribution

This app is a modified version of OneXray. 1VPN modifies it and publishes the result under the
GNU General Public License, version 3. [LICENSE](LICENSE) holds the full text.
[CHANGELOG.md](CHANGELOG.md) records each release: its date, the upstream commit it builds on and
the changes it makes.
