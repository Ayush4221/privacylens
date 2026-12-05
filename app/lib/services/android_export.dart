import 'dart:typed_data';

import 'package:gal/gal.dart';

Future<void> savePng(Uint8List bytes, String filename) => Gal.putImageBytes(
  bytes,
  name: filename.replaceFirst(RegExp(r'\.png$'), ''),
);
