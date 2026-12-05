import 'dart:typed_data';

import 'package:gal/gal.dart';

bool canSharePng() => true;

Future<void> savePng(Uint8List bytes, String filename) => Gal.putImageBytes(
  bytes,
  name: filename.replaceFirst(RegExp(r'\.png$'), ''),
);
