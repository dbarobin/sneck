# Developing Sneck

You need Xcode 26 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

```sh
swift test --package-path Packages/SneckKit   # logic, with stand-ins for the system
xcodegen && open Sneck.xcodeproj              # the app
scripts/build.sh                              # universal installers in build/out
```

Everything the app is built from is in Git, and there are no third-party packages. With the same commit and the same Xcode, the Apple silicon code in `Sneck.app` comes out identical, byte for byte. The Intel code can differ in a few bytes, where the linker picks another copy of the same reference. The 0.1.0 release is built with Xcode 26.6 on GitHub Actions. The dmg and zip around it contain dates, so their checksums differ each time.

Run `xcodegen` again after adding or removing files. The project file is generated and not in Git.

Some checks need a real Mac. This one changes seven settings for about a second each and puts them back:

```sh
SNECK_LIVE_TESTS=1 swift test --package-path Packages/SneckKit --filter LiveTests
```

A debug build draws every window with sample data: `Sneck --snapshots <folder>`. The README pictures come from there.

## Architecture

| Path | Contents |
|---|---|
| `Packages/SneckKit/Sources/SneckCore` | The switch protocol, registry, store and preferences; no system calls |
| `…/SneckBridge` | Private frameworks, in Objective-C, looked up at run time |
| `…/SneckSystem` | Everything else that talks to macOS |
| `…/SneckSwitches` | The 29 switches and their catalog |
| `App` | Menu bar panel, preferences, overlays, shortcuts |
| `Helper` | The root helper for power settings |

- A switch reports a `SwitchSnapshot` read from the system. The store reads it again after each change, and a change macOS ignored is an error.
- If the state cannot be read, `isOn` is `nil` and the switch acts as a button. It never guesses.
- Private calls check that the class, method and signature exist, and report "unavailable" if not.
- The helper takes no paths or commands, and accepts only the copy of Sneck that installed it.

## Adding a switch

1. Write it in `SneckSwitches`. `BasicSwitch` covers most cases with two closures.
2. Register it in `Catalog.swift`.
3. Add `switch.<id>` to `App/Resources/Localizable.xcstrings`, and one sentence as `info.<id>`, in English and Chinese. Draw a 64 × 64 SVG for `Assets.xcassets/Switches`, in the style of the others.
4. If it has options, add a view to `SwitchSettingsView.swift`.

A test fails if a string or illustration is missing, or a symbol is too new for macOS 14.

## Releasing

```sh
scripts/version.sh 0.2.0
git commit -am "Release 0.2.0" && git tag v0.2.0
git push origin main v0.2.0
```

Write the release notes in `.github/release-notes/v0.2.0.md` before you tag; without that file, GitHub generates them. Pushing a `v*` tag builds the installers, creates a GitHub Release with `SHA256SUMS.txt`, and commits the new version and checksum to `Casks/sneck.rb`. To redo the last step by hand, run `scripts/update-cask.sh 0.2.0`.

Releases are signed ad hoc. To sign with a Developer ID and notarize, add the repository secrets `APPLE_CERTIFICATE` (a base64 `.p12`), `APPLE_CERTIFICATE_PASSWORD`, `APPLE_SIGNING_IDENTITY`, `APPLE_ID`, `APPLE_PASSWORD` and `APPLE_TEAM_ID`.

After editing `assets/logo/sneck.svg`, run `swift scripts/make-icons.swift`.
