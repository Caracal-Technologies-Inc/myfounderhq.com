import 'package:flutter_test/flutter_test.dart';
import 'package:shopspace/desktop_update.dart';

const asset = 'ShopSpace-Windows-x64.zip';
const otherAsset = 'ShopSpace-macOS-AppleSilicon.zip';
final digest = 'sha256:${List.filled(64, 'a').join()}';

Map<String, dynamic> release(int build, {String name = asset, String? hash, bool draft = false, bool prerelease = true, String? url}) => {
  'tag_name': 'shopspace-v$build', 'draft': draft, 'prerelease': prerelease,
  'assets': [{
    'name': name, 'size': 12345, 'digest': hash ?? digest,
    'browser_download_url': url ?? 'https://github.com/Caracal-Technologies-Inc/myfounderhq.com/releases/download/shopspace-v$build/$name',
  }],
};

void main() {
  test('selects newest compatible and verified build', () {
    final selected = selectDesktopRelease([release(3), release(6, name: otherAsset), release(4), release(2)], 2, asset);
    expect(selected?.build, 4);
    expect(selected?.size, 12345);
  });
  test('rejects HQ releases even with the ShopSpace asset name', () {
    final hqRelease = release(7);
    hqRelease['tag_name'] = 'desktop-v7';
    final magicRelease = release(8)..['tag_name'] = 'magic-v8';
    expect(selectDesktopRelease([hqRelease, magicRelease], 1, asset), isNull);
  });
  test('does not downgrade or reinstall current version', () {
    expect(selectDesktopRelease([release(5), release(4)], 5, asset), isNull);
  });
  test('rejects invalid digest, foreign URL and draft', () {
    expect(selectDesktopRelease([
      release(7, hash: 'sha256:bad'),
      release(8, url: 'https://example.com/file.zip'),
      release(9, draft: true),
      release(10, prerelease: false),
    ], 5, asset), isNull);
  });
}

