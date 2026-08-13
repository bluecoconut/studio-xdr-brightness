# Studio XDR Brightness

A tiny native macOS utility that reads the Studio Display XDR's actual panel
output and enables its 1,000-nit Aurora backlight range for SDR desktop use.

![Studio XDR Brightness](docs/app.png)

## What it does

- Finds a connected external display that exposes Apple's Aurora brightness properties.
- Shows physical panel output, base SDR luminance, Aurora multiplier, Aurora maximum, ambient light, and Auto Brightness state.
- Sets the standard brightness control to 100%, then asks the display for its own reported maximum Aurora multiplier.
- Restores the normal SDR range by setting the Aurora multiplier back to `1.0`.

There are no serial numbers, display IDs, calibration values, analytics,
network requests, login items, or machine-specific paths in the source. The
multiplier is calculated at runtime from the connected display; it is not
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
- Enabling Aurora also moves the normal brightness control to 100%; resetting Aurora leaves that base control at 100%.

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

For public binary releases, replace the ad-hoc signing step with your Developer
ID Application identity and notarization workflow.

## How the control works

The app reads these display properties at runtime:

- `DisplayBrightnessMax`
- `DisplayNitsKey`
- `DisplayNitsMaxAurora`
- `NitsPhysical`
- `AuroraFactor`
- `AggregatedLux`
- `DisplayBrightnessAuto`

To enable the extended range, it sets normal brightness to `1.0`, computes
`DisplayNitsMaxAurora / DisplayBrightnessMax`, and sends that value using
`AuroraFactorWithFade`. The reset button sends an Aurora factor of `1.0`.

## License

MIT. See [LICENSE](LICENSE).
