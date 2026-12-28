# Luna

An add-on manager for [LiveContainer](https://github.com/LiveContainer/LiveContainer). It installs add-ons and tweaks from sources or files, signs them and keeps them updated.

Needs iOS 15 or later and [LiveContainer nightly](https://github.com/LiveContainer/LiveContainer/releases/tag/nightly) with a certificate imported.

## Installing

1. Download `Luna.framework.zip` from [Releases](https://github.com/NightContainer/Luna/releases/latest).
2. Unzip it in the Files app and move `Luna.framework` to `LiveContainer/Tweaks/UIAddOns`.
3. In LiveContainer's Tweaks tab, open `UIAddOns` and sign it.
4. Restart LiveContainer.

Luna can update itself after that.

## Packages

A package is a zip with one `.framework` or `.dylib` in it. Luna can also import a bare `.framework` or `.dylib`.

These keys in the framework's `Info.plist` are optional:

- `LunaTarget` (string): `LiveContainer` (the default) installs it in `Tweaks/UIAddOns`, `Guests` in `Tweaks/global`. LiveContainer loads the latter into every apps.
- `LunaDependencies` (dictionary): the packages it needs, as `com.example.other` = `^1.2`. Luna installs them first, from the same source if it has them, or else from any other. The source has to list them too.

| Version | |
| --- | --- |
| `1.0`, `>=1.0` | 1.0 or later |
| `>1.0`, `<2.0`, `<=2.0`, `=1.2` | The usual |
| `^1.2` | 1.2 or later, below 2.0 (`^0.1.2`: below 0.2) |
| `>=1.0 <2.0` | Both |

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
          "dependencies": {"com.example.other": "^1.2"},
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
