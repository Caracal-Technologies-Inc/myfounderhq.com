import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

const markerName = 'shopspace-desktop.marker';

Directory targetDirectory() {
  final home = Platform.environment[Platform.isWindows ? 'LOCALAPPDATA' : 'HOME'];
  if (home == null || home.isEmpty) throw StateError('Missing user home.');
  return Directory(Platform.isWindows
      ? p.join(home, 'ShopSpace', 'app')
      : p.join(home, 'Applications', 'ShopSpace.app'));
}

File marker(Directory app) => File(Platform.isWindows
    ? p.join(app.path, markerName)
    : p.join(app.path, 'Contents', 'Resources', markerName));

bool validInstall(Directory app) {
  if (FileSystemEntity.typeSync(app.path, followLinks: false) != FileSystemEntityType.directory ||
      !marker(app).existsSync() || marker(app).readAsStringSync().trim() != 'ShopSpace.ai Desktop') {
    return false;
  }
  return Platform.isWindows
      ? File(p.join(app.path, 'shopspace.exe')).existsSync() &&
        File(p.join(app.path, 'shopspace_updater.exe')).existsSync()
      : File(p.join(app.path, 'Contents', 'Info.plist')).existsSync() &&
        File(p.join(app.path, 'Contents', 'Helpers', 'ShopSpaceUpdater')).existsSync();
}

Future<bool> parentRunning(int parentPid) async {
  if (Platform.isWindows) {
    final result = await Process.run('tasklist.exe', ['/FI', 'PID eq $parentPid', '/FO', 'CSV', '/NH']);
    if (result.exitCode != 0) throw StateError('Cannot check whether the desktop process exited.');
    return result.stdout.toString().contains(',"$parentPid",');
  }
  return (await Process.run('/bin/kill', ['-0', '$parentPid'])).exitCode == 0;
}

Future<void> runChecked(String executable, List<String> args, {Map<String, String>? environment}) async {
  final result = await Process.run(executable, args, environment: environment);
  if (result.exitCode != 0) throw StateError('$executable failed: ${result.stderr}');
}

Future<void> launch(Directory app) async {
  if (Platform.isWindows) {
    await Process.start(p.join(app.path, 'shopspace.exe'), [],
      workingDirectory: app.path, mode: ProcessStartMode.detached);
  } else {
    await runChecked('/usr/bin/open', ['-n', app.path]);
  }
}

Future<void> main(List<String> args) async {
  if (!(Platform.isWindows || Platform.isMacOS) || args.length != 3) exit(2);
  final zip = File(args[0]);
  final digest = args[1];
  final parentPid = int.tryParse(args[2]);
  if (parentPid == null || parentPid <= 1 || !RegExp(r'^[a-f0-9]{64}$').hasMatch(digest)) exit(2);
  final target = targetDirectory();
  final parent = target.parent;
  if (!validInstall(target)) exit(2);
  final log = File(p.join(parent.path, 'ShopSpace-update.log'));
  Future<void> record(String message) async {
    await log.writeAsString('${DateTime.now().toIso8601String()} $message\n', mode: FileMode.append, flush: true);
  }

  Directory? staging;
  Directory? backup;
  var parentExited = false;
  var swapped = false;
  try {
    if (!zip.existsSync() || (await sha256.bind(zip.openRead()).first).toString() != digest) {
      throw StateError('Update package failed integrity verification.');
    }
    for (var count = 0; count < 60; count++) {
      if (!await parentRunning(parentPid)) {
        parentExited = true;
        break;
      }
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    if (!parentExited) throw StateError('Desktop app did not exit.');
    staging = await parent.createTemp('.shopspace-stage-');
    if (Platform.isWindows) {
      await runChecked('powershell.exe', ['-NoProfile', '-NonInteractive', '-Command',
        r'Expand-Archive -LiteralPath $env:SHOPSPACE_UPDATE_ZIP -DestinationPath $env:SHOPSPACE_UPDATE_STAGE -ErrorAction Stop'],
        environment: {'SHOPSPACE_UPDATE_ZIP': zip.path, 'SHOPSPACE_UPDATE_STAGE': staging.path});
    } else {
      await runChecked('/usr/bin/ditto', ['-x', '-k', zip.path, staging.path]);
    }
    final candidate = Platform.isWindows ? staging : Directory(p.join(staging.path, 'ShopSpace.app'));
    if (!validInstall(candidate)) throw StateError('Downloaded archive is not a complete desktop app.');
    if (Platform.isMacOS) {
      await runChecked('/usr/bin/codesign', ['--verify', '--deep', '--strict', candidate.path]);
    }
    final suffix = DateTime.now().millisecondsSinceEpoch;
    final backupPath = '${target.path}.backup-$suffix';
    if (FileSystemEntity.typeSync(backupPath, followLinks: false) != FileSystemEntityType.notFound) {
      throw StateError('Backup destination already exists.');
    }
    backup = await target.rename(backupPath);
    await candidate.rename(target.path);
    swapped = true;
    await launch(target);
    await record('Update installed. Previous version retained at ${backup.path}.');
  } catch (error) {
    await record('Update failed: $error');
    try {
      if (backup != null && backup.existsSync()) {
        if (swapped && target.existsSync()) {
          await target.rename('${target.path}.failed-${DateTime.now().millisecondsSinceEpoch}');
        }
        if (!target.existsSync()) await backup.rename(target.path);
      }
      if (parentExited && validInstall(target)) await launch(target);
    } catch (rollbackError) {
      await record('Rollback could not complete automatically: $rollbackError. Backup: ${backup?.path}');
    }
    exitCode = 1;
  } finally {
    // Remove only the fresh staging directory we created; never delete backups.
    if (staging != null && staging.existsSync()) {
      try { await staging.delete(recursive: true); } catch (_) {}
    }
  }
}

