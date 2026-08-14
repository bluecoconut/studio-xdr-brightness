# Studio XDR Brightness

A tiny native macOS utility that reads the Studio Display XDR's actual panel
output and enables its 1,000-nit Aurora backlight range for SDR desktop use.

It lives in the menu bar, appears only when a compatible display is connected
by default, and updates its readings once per second while running.

## Download

Download `Studio-XDR-Brightness.zip` from the
[latest GitHub Release](https://github.com/bluecoconut/studio-xdr-brightness/releases/latest),
unzip it, and move the app to `/Applications`.

The downloadable build is ad-hoc signed, not Developer ID signed or notarized.
On first launch, macOS may require you to Control-click the app, choose **Open**,
and confirm. Do not bypass Gatekeeper for a copy obtained anywhere other than
this repository's Releases page.

## What it does

- Finds a connected external display that exposes Apple's Aurora brightness properties.
- Shows live physical panel output, Aurora multiplier, ambient light, and Auto Brightness state.
- Toggles the extended Aurora range without changing the standard brightness-slider position.
- Provides a separate **Set to 1000 nits** command that enables Aurora and moves brightness to 100%.
- Supports Launch at Login and configurable menu-bar visibility.

The menu-bar icon can be configured to hide always, show always, or appear only
when a compatible display is connected. If hidden, reopening the app brings up
Settings. Launch at Login uses macOS's native `SMAppService` and is enabled only
when you turn it on.

There are no serial numbers, stored display IDs, calibration values, analytics,
network requests, bundled helper tools, or machine-specific paths in the source.
The multiplier is calculated at runtime from the connected display; it is not
hard-coded to `1.666`.

## Compatibility

Tested on:

- Apple Studio Display XDR (5K, 120 Hz)
- macOS 26.5.2
- Apple silicon

The app selects the main compatible external display first, otherwise the
first compatible external display reported by CoreGraphics. Ordinary Studio
Display and Pro Display XDR models have not been tested. A display that does
not expose `DisplayNitsMaxAurora` will be treated as unsupported.

## Important caveat: private APIs

This project dynamically calls undocumented interfaces in Apple's private
`DisplayServices` and `CoreBrightness` frameworks. It does not patch macOS or
install a driver, but Apple may rename, restrict, or remove these interfaces in
any macOS update. Consequences:

- This is experimental software, not an Apple-supported brightness mode.
- It is unsuitable for the Mac App Store.
- A public binary should be Developer ID signed and notarized by its publisher.
- The setting can reset after sleep, restart, display reconnection, a reference-preset change, or an OS decision.
- The **Set to 1000 nits** command intentionally moves the normal brightness control to 100%. The Aurora switch itself preserves the slider position.

The display and macOS remain responsible for thermal and hardware protection.
High sustained luminance also uses more power and may be uncomfortable in a
dark room.

## Build

Requirements:

- macOS 26 or later
- Xcode 26 command-line tools

```sh
git clone https://github.com/bluecoconut/studio-xdr-brightness.git
cd studio-xdr-brightness
make app
open "build/Studio XDR Brightness.app"
```

The build script creates a universal `arm64` + `x86_64` app by default and
ad-hoc signs it. Override the architectures or deployment target if needed:

```sh
ARCHS="arm64" MACOSX_DEPLOYMENT_TARGET=26.0 make app
```

Create a distributable zip with:

```sh
make release
```

GitHub Actions runs the same build on every push to `main`, pull request, and
manual dispatch. Successful runs expose the app zip under **Actions ›
Artifacts**. Tags matching `v*` also publish that zip as a GitHub Release asset.

For public binary releases, replace the ad-hoc signing step with your Developer
ID Application identity and notarization workflow.

## How the control works

The app reads these display properties at runtime:

- `DisplayBrightnessMax`
- `DisplayNitsMaxAurora`
- `NitsPhysical`
- `AuroraFactor`
- `AggregatedLux`
- `DisplayBrightnessAuto`

To enable the extended range, the app computes
`DisplayNitsMaxAurora / DisplayBrightnessMax` and sends that value using
`AuroraFactorWithFade`. The switch sends an Aurora factor of `1.0` for normal
behavior and does not write to the brightness slider. **Set to 1000 nits** is
the explicit action that also sets normal brightness to `1.0`.

## License

MIT. See [LICENSE](LICENSE).
