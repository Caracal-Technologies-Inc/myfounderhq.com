import 'dart:io';
import 'package:core_desktop/connected_apps.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  test('independent product install paths and marker validation', () {
    final home = Directory.systemTemp.createTempSync('core-app-test-');
    addTearDown(() => home.deleteSync(recursive: true));
    final magic = CoreProduct.magic;
    final hq = CoreProduct.headquarters;
    final magicRoot = magic.installDirectory(home: home.path, windows: true)!;
    final hqRoot = hq.installDirectory(home: home.path, windows: true)!;
    expect(magicRoot.path, isNot(hqRoot.path));
    magicRoot.createSync(recursive: true);
    File(p.join(magicRoot.path, magic.windowsExe)).writeAsStringSync('');
    File(p.join(magicRoot.path, 'magic_business_suite_updater.exe')).writeAsStringSync('');
    File(p.join(magicRoot.path, magic.marker)).writeAsStringSync('MyFounderHQ Desktop');
    expect(magic.isInstalled(home: home.path, windows: true), isFalse);
    File(p.join(magicRoot.path, magic.marker)).writeAsStringSync('MAGIC Business Suite Desktop\n');
    expect(magic.isInstalled(home: home.path, windows: true), isTrue);
    expect(hq.isInstalled(home: home.path, windows: true), isFalse);
  });
  test('release catalog accepts only correct channel, platform and digest', () {
    final magic = CoreProduct.magic;
    const name = 'MagicBusinessSuite-Windows-x64.zip';
    Map<String, dynamic> release(String tag, {String asset = name, String? url, String? digest}) => {
      'tag_name': tag, 'draft': false, 'prerelease': true,
      'assets': [{'name': asset, 'browser_download_url': url ??
        'https://github.com/${CoreProduct.repository}/releases/download/$tag/$asset',
        'digest': digest ?? 'sha256:${List.filled(64, 'a').join()}', 'size': 123}],
    };
    final url = magic.selectDownload([
      release('desktop-v99'), release('magic-v1'), release('magic-v9', asset: 'MagicBusinessSuite-macOS-Intel.zip'),
      release('magic-v2'), release('magic-v3', url: 'https://example.com/a.zip'),
      release('magic-v4', digest: 'bad'),
    ], name);
    expect(url?.path, endsWith('/magic-v2/$name'));
    expect(magic.selectDownload([release('desktop-v99')], name), isNull);
  });
}
