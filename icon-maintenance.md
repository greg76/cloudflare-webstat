# Icon maintenance

Normal builds copy `WebStats/Assets/WebStatsIcon.icns` into the app and widget bundles without regenerating it. The separate `WebStats/Assets.xcassets` catalog retains the PNG artwork but is not used by the command-line build.

## Checked-in artwork

The ICNS artwork uses a 1024 × 1024 transparent canvas with the 824 × 824 artwork centered, leaving 100 px on each edge. It contains 1× and 2× representations for 16, 32, 128, 256, and 512 pt sizes.

Its smallest ICNS entries use inline ARGB alpha data, and the PNG payloads omit DPI metadata. Keep this file as-is when only rebuilding the app.

## TODO: Size-specific artwork

The current ICNS representations use the same detailed design at every size. Create simpler variants so small icons remain recognizable instead of shrinking the text into indistinct marks.

- [ ] Design 16–32 pt variants using the cloud and a bold chart line, without numbers or percentage text. Check both 1× and 2× representations at their intended display sizes.
- [ ] Evaluate removing the percentage text at 128 pt while retaining the main number.
- [ ] Keep the full artwork for 256–512 pt sizes.
- [ ] Package the variants into the static ICNS, rebuild, and verify the app and widget gallery icons on macOS. Normal builds should continue to copy the ICNS without generating artwork.

## Replacing the icon

Apple's `iconutil` can convert a standard `.iconset` folder into ICNS. An iconset uses PNGs such as `icon_16x16.png`, `icon_16x16@2x.png`, through `icon_512x512@2x.png`.

Start from artwork with the same centered transparent margin. From the repository root, with a prepared `AppIcon.iconset` folder, run:

```sh
iconutil --convert icns --output WebStats/Assets/WebStatsIcon.icns AppIcon.iconset
```

`iconutil` may encode the small entries differently from the checked-in file. After replacing it, rebuild and check the app and widget gallery icons on macOS before keeping the change.

Refer to Apple's [iconutil guidance](https://developer.apple.com/library/archive/documentation/GraphicsAnimation/Conceptual/HighResolutionOSX/Optimizing/Optimizing.html).
