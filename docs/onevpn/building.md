# Building for Android

Android is the app's first target. These steps build it from a clean clone with the pins in
`tool/pins.env`. `tool/build.sh` needs a git checkout. A bare source archive does not build.

## 1. Toolchain

- Install [mise](https://mise.jdx.dev/) and run `mise install`. `mise.toml` pins Flutter.
- Install the Android SDK, JDK 17 and the NDK at `ANDROID_NDK_VERSION`. Set `ANDROID_HOME`.
- The libXray build needs Python 3.9 or later and Go at `GO_VERSION`.

## 2. The libXray aar

The aar carries the Xray core. It is not committed. Stage it as `android/app/libs/libXray.aar`,
either the published aar or one you build from source.

Release builds use the aar of the prerelease `libxray-<first 7 characters of LIBXRAY_SHA>` on the
Releases page of the project's repository. The project's libXray workflow builds and publishes
it. It builds from `LIBXRAY_SHA` and `XRAY_CORE_REF` with the pinned Go, gomobile and NDK.
`tool/build.sh` checks the aar's SHA-256 against `LIBXRAY_AAR_SHA256` and refuses any other aar.

To build the aar from source, run the workflow's recipe. It checks out libXray at `LIBXRAY_SHA`,
which pins Xray-core at `XRAY_CORE_REF`. Then libXray's own build script builds the aar.

```sh
. tool/pins.env
git clone https://github.com/XTLS/libXray.git ../libXray
git -C ../libXray checkout --detach "$LIBXRAY_SHA"
(cd ../libXray \
  && export LIBXRAY_GOMOBILE_VERSION ANDROID_NDK_HOME="$ANDROID_HOME/ndk/$ANDROID_NDK_VERSION" \
  && export PATH="$(go env GOPATH)/bin:$PATH" \
  && python3 build/main.py android)
mkdir -p android/app/libs && cp ../libXray/libXray.aar android/app/libs/
unzip -p android/app/libs/libXray.aar jni/arm64-v8a/libgojni.so > /tmp/libgojni.so
go version -m /tmp/libgojni.so | grep -E 'go1|xray-core|x/mobile'
```

The xray-core line names the commit of `XRAY_CORE_REF`, a tag or a full commit. The x/mobile
line matches `LIBXRAY_GOMOBILE_VERSION`. The Go line reads `GO_VERSION`.

Add `--unpinned-core` to each Android build with this aar, as in
`mise exec -- tool/build.sh --apk --unpinned-core`. The build prints `unpinned core:` with the
aar's SHA-256 and the pin. The hash differs from the pin, because each native library in the aar
records the directory libXray was built in. A signed build attestation is coming for the
published aar, so you can verify its origin without a rebuild.

## 3. The geodata

The app bundles two routing lists from pinned v2fly releases. Stage them in `assets/dat/`. An
app build fails when either file is empty or missing. The bundle timestamp in
`assets/dat/timestamp.txt` is the older of the two release times, in Unix seconds. The build
script writes it from the release tags on every run.

```sh
. tool/pins.env
mkdir -p assets/dat
curl -fL -o assets/dat/geoip.dat \
  "https://github.com/v2fly/geoip/releases/download/$GEOIP_RELEASE/geoip.dat"
curl -fL -o assets/dat/geosite.dat \
  "https://github.com/v2fly/domain-list-community/releases/download/$GEOSITE_RELEASE/dlc.dat"
printf '%s  %s\n' "$GEOIP_SHA256" assets/dat/geoip.dat "$GEOSITE_SHA256" assets/dat/geosite.dat \
  | shasum -a 256 -c
```

## 4. The defines

Create `env/local.json`, a JSON object whose keys are the defines below, and fill in the values
you have. The file is not part of this tree. It holds credentials, so never commit it. App
builds read it. The test run does not.

- `ONEVPN_UUID`, `ONEVPN_PBK` and `ONEVPN_SID` configure the free locations. Empty, no free
  location connects.
- `ONEVPN_FREE_NODES` carries the free locations. Leave it empty in `env/local.json` and write
  `env/free-nodes.json` instead, as below. Empty, the picker lists no free city, only the
  locked locations. A build that sets the three connection defines fails without it.
- `ONEVPN_FAILOVER_DOMAINS` names the domains the app reaches the service on. It is a list
  of bare hostnames separated by commas, in priority order. The first is the primary.
  Spaces and letter case around an entry do not matter. Empty, sign-in and every account
  call report that the server could not be reached. No connection completes either, because
  no probe answers. A list with an empty entry, a duplicate, a scheme,
  a path, a port, a wildcard or an IP literal fails every app build. The release build
  also refuses an empty list.
- `ONEVPN_RC_SDK_KEY` is the store SDK key. Empty, the paywall shows placeholder pricing.
  A RevenueCat Test Store key, with the `test_` prefix, makes the store SDK simulate billing
  in a debug build. That build never opens a Play sheet. A debug build for a device test
  against Google Play takes RevenueCat's public key for the Play app, with the `goog_`
  prefix. Its `env/local.json` also sets `ONEVPN_FAKE_PURCHASES` to `false`. The release
  build refuses a `test_` key.
- `ONEVPN_FAKE_PURCHASES` set to `true` runs the paywall against a local fake store.
- `ONEVPN_ADMOB_APP_ID_ANDROID` and `ONEVPN_ADMOB_INTERSTITIAL_ANDROID` are the AdMob app and
  interstitial ids. Empty, the build takes Google's test ids.
- `ONEVPN_UMP_DEBUG_GEOGRAPHY` and `ONEVPN_UMP_TEST_DEVICE` force a consent debug geography
  for a demo. The geography is `eea` or `other`. The device is the hashed id the consent
  platform logs. Empty, the consent request carries no debug settings.
  `ONEVPN_ADS_TEST_DEVICE` is the hashed id the Mobile Ads SDK logs. It makes that device
  receive test creatives. Empty, the SDK gets no test device. The release bundle never reads
  these three, because `--aab` writes its defines from a fixed list without them.

### The free nodes

`env/free-nodes.json` lists the free locations. It is not part of this tree either, so never
commit it. `tool/build.sh --apk` and `--ios` encode it in base64 on one line and pass it as
`ONEVPN_FREE_NODES` in a second define file after `env/local.json`. A value in both places fails
the build.

The file holds one key, `locations`. Each location has exactly `city`, `cityCode`, `country`,
`countryCode` and `servers`. Each server has exactly `ip`, an IPv4 address, an optional `ip6`,
an IPv6 address, and `realityServerName`, the host name the server presents. An unknown key,
an address named twice or a city code named twice fails every app build, and so does a
malformed value. The picker lists the cities in file order. A server's position in its city
names its row, so add a server at the end of its city and remove one from the end. This example
uses documentation addresses and reserved names:

```json
{
  "locations": [
    {
      "city": "Amsterdam",
      "cityCode": "ams",
      "country": "Netherlands",
      "countryCode": "nl",
      "servers": [
        {"ip": "192.0.2.11", "realityServerName": "www.example.com"},
        {"ip": "192.0.2.12", "ip6": "2001:db8:a::12", "realityServerName": "www.example.org"}
      ]
    },
    {
      "city": "Singapore",
      "cityCode": "sgp",
      "country": "Singapore",
      "countryCode": "sg",
      "servers": [
        {"ip": "198.51.100.21", "realityServerName": "www.example.com"}
      ]
    }
  ]
}
```

The build prints the counts it read, here 2 cities and 3 servers, and never an address. A plain
`flutter run` needs the define passed by hand, with the output of
`base64 < env/free-nodes.json | tr -d '\n'` as its value.

## 5. Test and build

```sh
mise exec -- tool/build.sh --test                  # the CI gate, with no native input needed
mise exec -- tool/build.sh --apk                   # build/app/outputs/flutter-apk/app-debug.apk
mise exec -- tool/build.sh --apk --unpinned-core   # with an aar built from source
```

## 6. Release bundle

`tool/build.sh --aab` builds the release bundle at
`build/app/outputs/bundle/release/app-release.aab`. It reads the version from
`tool/release.env` and the defines from the environment, never `env/local.json` or
`env/free-nodes.json`. It sets `ONEVPN_FAKE_PURCHASES` to `false` and refuses an empty or `test_`
store key and an empty failover list. `ONEVPN_FREE_NODES` in the environment is the file in base64,
and the bundle refuses it empty or with a loopback, private, link-local or documentation address.

The bundle is unsigned. `--aab --signed` signs it with your own upload key, named in
`android/keystore/keystore.properties`. A release never signs with the debug key.
