# MyFounderHQ desktop installation and updates

Development builds are published as **pre-releases** tagged `desktop-v<build>` in the GitHub repository. This is a direct-distribution test channel, separate from the production website and app stores.

## One-time installation

- Windows: extract the application ZIP into the dedicated per-user folder `%LOCALAPPDATA%\MyFounderHQ\app`. Keep all DLLs, data, updater and marker alongside `myfounderhq_flutter.exe`.
- Mac: extract the correct Intel or Apple Silicon ZIP. Create `~/Applications` if needed and move `MyFounderHQ.app` there. No administrator installation is necessary.

The app must run from that dedicated folder for updates to be enabled. If macOS or Windows rejects an unsigned development build, do not disable the operating system's security checks. Production distribution needs appropriate platform code signing and, on macOS, notarization.

## Check for updates

Use the button in the app header. It checks the fixed public GitHub release channel for a higher compatible build and requires a SHA-256 digest in the release asset metadata. The app verifies the downloaded bytes before starting a separate updater; the updater verifies again, waits for the old app to exit, stages the archive, retains a backup and launches the new app. If installation or launch fails, it attempts to restore the previous directory. A log is saved beside the installation folder as `MyFounderHQ-update.log`.

The SHA-256 check provides transport/integrity validation against GitHub metadata, not independent publisher signing. Treat this as a development-only distribution channel. Do not embed GitHub tokens, Supabase service-role keys or user data in update packages.

The previous application's directory is retained as a versioned backup; this initial mechanism does not automatically delete backups or verify long-term app health post-launch. Data must be stored separately from the install directory before migrating real user data.


## Editable workspaces

Use the plus beside Workspaces to add a category. Each category's menu allows adding pages, renaming, and deleting the category. Pages have their own rename/delete menu and Add widget button. Widgets are independent instances of reusable widget types. The first supported type is Content (a name and optional notes). Deletion requires confirmation.

Changes are saved locally for the current OS user outside the app install directory:

- Windows: `%LOCALAPPDATA%\MyFounderHQ\data\workspaces.json`
- macOS: `~/Library/Application Support/MyFounderHQ/workspaces.json`

The last saved file is retained as `workspaces.json.bak`. The workspace document is local plain JSON, not a cloud-synced or encrypted store. An unreadable data file disables editing rather than overwriting the file with defaults.

## Widget canvas

Every page uses the same responsive widget canvas. Select Add widget and choose a widget type. Open the widget menu to select full, half, or one-third width; move it earlier or later in the page; edit it; or delete it. Smaller windows automatically stack tiles when there is insufficient space, without changing their saved widths. Existing Build 6 elements load as full-width Content widgets. Widget type, order and width are saved in the same local workspace data file. Drag-and-drop placement and further functional widget types are not part of this build.
