import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

bool canSharePng() {
  final navigator = web.window.navigator;
  if (!navigator.has('canShare')) return false;
  final png = web.File(
    [''.toJS].toJS,
    'safe-copy.png',
    web.FilePropertyBag(type: 'image/png'),
  );
  return navigator.canShare(web.ShareData(files: [png].toJS));
}

Future<void> savePng(Uint8List bytes, String filename) async {
  final blob = web.Blob(
    [bytes.toJS].toJS,
    web.BlobPropertyBag(type: 'image/png'),
  );
  final url = web.URL.createObjectURL(blob);
  final anchor = web.HTMLAnchorElement()
    ..href = url
    ..download = filename
    ..style.display = 'none';
  web.document.body?.append(anchor);
  try {
    anchor.click();
  } finally {
    anchor.remove();
    Future<void>.delayed(
      const Duration(seconds: 5),
      () => web.URL.revokeObjectURL(url),
    );
  }
}
