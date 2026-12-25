import 'dart:io';
import 'package:core_desktop/connected_apps.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  test('independent product install paths and marker validation', () {
    final home = Directory.systemTemp.createTempSync('core-app-test-');
    addTearDown(() => home.deleteSync(recursive: true));
    final shop = CoreProduct.shopspace;
    final hq = CoreProduct.headquarters;
    expect(CoreProduct.values.map((product) => product.installDirectory(home: home.path, windows: true)!.path).toSet(), hasLength(3));
    expect(CoreProduct.values.map((product) => product.tagPrefix).toSet(), hasLength(3));
    final shopRoot = shop.installDirectory(home: home.path, windows: true)!;
    final hqRoot = hq.installDirectory(home: home.path, windows: true)!;
    expect(shopRoot.path, isNot(hqRoot.path));
    shopRoot.createSync(recursive: true);
    File(p.join(shopRoot.path, shop.windowsExe)).writeAsStringSync('');
    File(p.join(shopRoot.path, 'shopspace_updater.exe')).writeAsStringSync('');
    File(p.join(shopRoot.path, shop.marker)).writeAsStringSync('MyFounderHQ Desktop');
    expect(shop.isInstalled(home: home.path, windows: true), isFalse);
    File(p.join(shopRoot.path, shop.marker)).writeAsStringSync('ShopSpace.ai Desktop\n');
    expect(shop.isInstalled(home: home.path, windows: true), isTrue);
    expect(hq.isInstalled(home: home.path, windows: true), isFalse);
  });
  test('release catalog accepts only correct channel, platform and digest', () {
    final shop = CoreProduct.shopspace;
    const name = 'ShopSpace-Windows-x64.zip';
    Map<String, dynamic> release(String tag, {String asset = name, String? url, String? digest}) => {
      'tag_name': tag, 'draft': false, 'prerelease': true,
      'assets': [{'name': asset, 'browser_download_url': url ??
        'https://github.com/${CoreProduct.repository}/releases/download/$tag/$asset',
        'digest': digest ?? 'sha256:${List.filled(64, 'a').join()}', 'size': 123}],
    };
    final url = shop.selectDownload([
      release('desktop-v99'), release('magic-v100'), release('shopspace-v1'), release('shopspace-v9', asset: 'ShopSpace-macOS-Intel.zip'),
      release('shopspace-v2'), release('shopspace-v3', url: 'https://example.com/a.zip'),
      release('shopspace-v4', digest: 'bad'),
    ], name);
    expect(url?.path, endsWith('/shopspace-v2/$name'));
    expect(shop.selectDownload([release('desktop-v99')], name), isNull);
  });
}

