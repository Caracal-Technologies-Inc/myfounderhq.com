# MAGIC Business Suite Desktop

Independent Flutter desktop app within the existing core suite repository. Run from the `native-desktop` branch. Release channel: `magic-v<build>`; HQ uses `desktop-v<build>`. Each uses its own binaries, updater marker, workspace store and package identifier.

## Install development releases

- Windows x64: extract all ZIP contents to `%LOCALAPPDATA%\MagicBusinessSuite\app`, then launch `magic_business_suite.exe`.
- macOS: extract `MagicBusinessSuite.app` from the ZIP matched to your processor and move it into `~/Applications`. Development builds are ad-hoc signed, not notarized. Verify the provenance and digest before opening.
- Select **Check for updates** within MAGIC to upgrade through its own channel. The existing updater verifies size and SHA-256 and stages the app with rollback.

## First build

The programmable categories/pages/widget canvas is adapted from MyFounderHQ Build 7. Includes editable Media Magic and POD Magic starting workspaces, persistent notes widgets and resizing/reordering. Actual production integrations (Canva, POD providers, asset export, etc.) will be implemented after defining the specific work flows; the app does not pretend those services are connected.

MyFounderHQ and MAGIC both show **Connected Apps** using the shared `packages/core_desktop` catalog: discover the peer in the intended installation location, launch it, or open a matching published development package in a browser. No cross-app account sync or data transfer is enabled yet.

Workspace data remains outside the install: Windows `%LOCALAPPDATA%\MagicBusinessSuite\data\workspaces.json`; macOS `~/Library/Application Support/MagicBusinessSuite/workspaces.json`.

## Develop

```
flutter create --org com.caracaltechnologies --platforms=macos --no-pub .
flutter pub get
flutter test test/desktop_update_test.dart test/desktop_shell_test.dart test/connected_apps_test.dart
flutter run -d macos --target lib/desktop_shell.dart
```

GitHub Actions packages Windows x64, Intel macOS and Apple Silicon macOS, subject to runner availability.
