import 'dart:io';
import 'package:shopspace/desktop_update.dart';
import 'package:shopspace/workspace_store.dart';

void main() {
  const asset = 'ShopSpace-Windows-x64.zip';
  Map<String, dynamic> release(String tag) => {
    'tag_name': tag,
    'draft': false,
    'prerelease': true,
    'assets': [{
      'name': asset,
      'size': 100,
      'digest': 'sha256:${List.filled(64, 'a').join()}',
      'browser_download_url': 'https://github.com/Caracal-Technologies-Inc/myfounderhq.com/releases/download/$tag/$asset',
    }],
  };
  if (selectDesktopRelease([release('desktop-v99'), release('shopspace-v1'), release('shopspace-v2')], 1, asset)?.build != 2) {
    throw StateError('Release selection mismatch');
  }
  if (selectDesktopRelease([release('desktop-v99')], 1, asset) != null) throw StateError('Cross-channel update');
  final directory = Directory.systemTemp.createTempSync('shopspace-smoke-');
  try {
    final store = WorkspaceStore(File('${directory.path}/workspaces.json'));
    final document = store.load();
    if (document.categories.map((entry) => entry.title).join(',') != 'Products,Orders,Storefronts,Customers') throw StateError('Seed mismatch');
    document.categories.first.pages.first.elements.add(WorkspaceElement(document.allocateId(), 'Campaign', 'Product draft notes', span: 6));
    store.save(document);
    final reloaded = store.load().categories.first.pages.first.elements.single;
    if (reloaded.body != 'Product draft notes' || reloaded.span != 6) throw StateError('Store roundtrip failed');
    print('PASS: ShopSpace-only update selection, commerce defaults and persistent widget roundtrip.');
  } finally { directory.deleteSync(recursive: true); }
}
