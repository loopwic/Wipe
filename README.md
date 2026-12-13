<p align="center">
  <img src="Wipe/Assets.xcassets/AppIcon.appiconset/Wipe-128@2x.png" width="96" alt="">
</p>

<h1 align="center">Wipe</h1>

<p align="center">
  A native macOS utility for cleaning your keyboard and displays.<br>
  <a href="README.zh-Hans.md">简体中文</a>
</p>

<p align="center">
  <img src="docs/wipe-en.png" width="552" alt="Wipe with a 3D laptop, a vertical mode selector and a one-minute timer">
</p>

Wipe temporarily blocks keyboard input, covers every connected display in black, or does both. Pick a mode, choose a duration and press **Return**. Hold **Esc for two seconds** or click **Stop Cleaning** to finish early.

## Run from source

Open [Wipe.xcodeproj](Wipe.xcodeproj) in Xcode 27, select the **Wipe** scheme and **My Mac**, then press **⌘R**. The project includes its 3D assets and has no external runtime dependencies. The deployment target is macOS 14. Development and tests use Xcode 27.2.

## Controls

| Mode | Shortcut | What happens |
| --- | --- | --- |
| Keyboard | ⌘1 | Blocks keystrokes from built-in and external keyboards. The mouse and trackpad stay active. |
| Screen | ⌘2 | Covers all displays in black. The keyboard stays active. |
| Both | ⌘3 | Blocks keystrokes and covers all displays. |

Click the keyboard, display or palm rest on the model to pick a mode. You can also click or drag the vertical selector, or scroll over the preview. Drag the model to rotate it, pinch to zoom and press **⌘0** to reset.

Choose 30 seconds, 1 minute, 2 minutes or 5 minutes. Wipe remembers the last mode and duration. On a black screen the controls fade after three seconds. Move the pointer to reveal them. The display brightness stays unchanged.

## Permissions and limits

Screen mode needs no Accessibility permission. For keyboard blocking, enable **Wipe** under **System Settings → Privacy & Security → Accessibility** and start again. The project uses ad hoc signing for local builds. You may need to renew the permission after a rebuild.

Wipe uses a Core Graphics event tap only while blocking keystrokes. It checks for Esc to end the session. It stores no typing history and makes no network requests. Power, Touch ID and some system shortcuts or gestures may still work. If the filter becomes unavailable, Wipe cancels the session.

## Development

SwiftUI and AppKit provide the controls, with Liquid Glass on macOS 26 and later. The preview uses RealityKit and Metal on macOS 15 and later, with a SceneKit fallback. Wipe follows the system language and supports English, Simplified Chinese, Traditional Chinese and Japanese. Translations live in [Localizable.xcstrings](Wipe/Localizable.xcstrings).

```sh
xcodebuild -project Wipe.xcodeproj -scheme Wipe -destination 'platform=macOS' test
xcodebuild -project Wipe.xcodeproj -scheme Wipe -destination 'platform=macOS' -configuration Release build
```

The tests use stand-ins for keyboard filtering and screen covers. They also exercise layout, localization, gestures, model geometry and rendering. To regenerate the project from [project.yml](project.yml), run `xcodegen generate`.

### Artwork

The [editable Blender model](Design/MacBookPro14.blend) uses relative links to [Studio](Wipe/Studio). Keep the two directories together. The model is an independent illustration of a 14-inch MacBook Pro. The [app icon](Design/Icon.swift), [key legends](Design/KeyLayout.swift) and [studio textures](Design/studio_maps.py) have their own generators.

To rebuild the model, use Python 3.13 on macOS. The following commands overwrite the model, textures and USDZ, so save any manual edits first.

```sh
python3.13 -m venv build/authoring
build/authoring/bin/python -m pip install -r Design/requirements.txt
build/authoring/bin/python Design/build_model.py build/work
xcrun usdchecker Wipe/Studio/MacBookPro14.usdz
```

## License

[MIT](LICENSE) © 2026 loopwic
