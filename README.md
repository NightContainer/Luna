# Luna

An add-on manager for [LiveContainer](https://github.com/LiveContainer/LiveContainer). It installs add-ons from sources
or files, signs them and keeps them updated.

Needs iOS 15 or later and
[LiveContainer nightly](https://github.com/LiveContainer/LiveContainer/releases/tag/nightly) with a certificate imported.

## Installing

1. Download `Luna.framework.zip` from [Releases](https://github.com/NightContainer/Luna/releases/latest).
2. Unzip it in the Files app and move `Luna.framework` to `LiveContainer/Tweaks/UIAddOns`.
3. In LiveContainer's Tweaks tab, open `UIAddOns` and sign it.
4. Restart LiveContainer.

Luna can update itself after that.

## Packages

A package is a zip with one `.framework` or `.dylib` in it. Luna can also import a bare `.framework` or `.dylib`.

- A framework replaces the installed one with the same `CFBundleIdentifier`. A `.dylib` replaces the one with the same
  file name, and can't be updated from a source.
- Luna won't install an add-on whose `MinimumOSVersion` is newer than the device's.
- `Icon.png` in the framework (square) is used when the source has no icon.
- Only the framework's main executable is signed.
- Luna doesn't rewrite library paths as LiveContainer does for tweaks. An add-on that links CydiaSubstrate needs its own
  `@rpath`.

## Luna sources

A source is a JSON file at an https address (http works on the local network):

```json
{
  "name": "Example",
  "description": "Above the list of packages",
  "iconURL": "images/source.png",
  "packages": [
    {
      "id": "com.example.addon",
      "name": "Example Add-On",
      "author": "Someone",
      "description": "One line, for lists",
      "longDescription": "For its page, with **bold** and [links](https://example.com).\n\nLine breaks are kept.",
      "homepage": "https://example.com",
      "iconURL": "images/icon.png",
      "bannerURL": "images/banner.jpg",
      "screenshotURLs": ["images/1.jpg", "images/2.jpg"],
      "versions": [
        {
          "version": "1.0",
          "date": "2026-12-27",
          "changelog": "First version",
          "size": 123456,
          "minOS": "16.0",
          "maxOS": "18.7.9",
          "devices": ["iphone", "ipad"],
          "downloadURL": "files/addon.zip",
          "sha256": "..."
        }
      ]
    }
  ]
}
```

Required:

- source: `name`, `packages`
- package: `id` (the framework's `CFBundleIdentifier`), `name`, `versions`
- version: `version`, `downloadURL`, `sha256`

Addresses can be relative to the source. Icons are square, and banners are cropped to about 2:1.

Luna offers the newest version the device supports. An add-on is only updated from the source it was installed from. An
imported one is updated from any source that has it.

Luna refreshes sources when LiveContainer starts and when its pages are opened, at most every five minutes (30 seconds
for a source's own page).

`livecontainer://luna-source?url=<percent-encoded address>` opens Add Source with the address filled in.

## Building

GitHub Actions builds each push and keeps the zip as an artifact of the run. On a Mac with Xcode, `bash build.sh` makes
`out/Luna.framework.zip`.

## Releasing

Publish a release with the version as its tag, such as `0.1.0`. GitHub Actions attaches `Luna.framework.zip`, and
[nightcontainer.github.io](https://github.com/NightContainer/nightcontainer.github.io) lists it within an hour. The
release's notes are shown under "What's New", as plain text. The rest of Luna's page comes from `luna.json`.

## Planned

- Dependencies, and tweaks for guest apps (`Tweaks/global`)
