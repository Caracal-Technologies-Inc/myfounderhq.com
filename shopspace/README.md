# ShopSpace.ai desktop

Third independent Flutter application in the core desktop suite. ShopSpace organizes commerce (products, orders, storefronts, customers). It uses the common workspace canvas and connected-app catalog. Its release channel is `shopspace-v<build>` and it cannot take updates from HQ or MAGIC.

## Initial build

- Editable categories and pages, persistent Content widgets, widget sizing and reordering.
- Connected Apps discovers and opens MyFounderHQ and MAGIC, or opens their matching release downloads. The reciprocal catalog is used by new builds of those apps.
- Independent installation, marker, updater, and local workspace storage.
- Commerce pages are editable workspaces: product data synchronization, storefront publication, payment providers, real orders, and account integration are not implemented yet.

## Installation

- Windows x64: extract all ZIP contents into `%LOCALAPPDATA%\ShopSpace\app` and launch `shopspace.exe`.
- macOS: extract the matching architecture package and move `ShopSpace.app` into `~/Applications`. This is an ad-hoc-signed, non-notarized development build; verify its provenance before opening.
- Use **Check for updates** in ShopSpace to check its own channel. The updater validates archive size, SHA-256, marker and expected location before staging a replacement with rollback.
- Workspace data remains outside the app in Windows `%LOCALAPPDATA%\ShopSpace\data\workspaces.json` or macOS `~/Library/Application Support/ShopSpace/workspaces.json`. It is not shared between machines yet.

## Development

```
flutter create --org com.caracaltechnologies --platforms=macos --no-pub .
flutter pub get
flutter analyze lib/desktop_shell.dart lib/desktop_update.dart tool/desktop_updater.dart
flutter test test/desktop_update_test.dart test/desktop_shell_test.dart test/connected_apps_test.dart
flutter run -d macos --target lib/desktop_shell.dart
```

The GitHub workflow packages separate Windows x64, macOS Intel and macOS Apple Silicon releases.
