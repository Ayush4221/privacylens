final _digits = RegExp(r'\p{Nd}{4,}', unicode: true);
final _formattedIdentifier = RegExp(
  r'(?<![\p{L}\p{Nd}])\p{Nd}(?:[\s()+.\-\u2010-\u2015]*\p{Nd}){6,}(?![\p{L}\p{Nd}])',
  unicode: true,
);
final _email = RegExp(r'[^\s@]+@[^\s@]+\.[^\s@]+');
final _formatCharacters = RegExp(r'\p{Cf}', unicode: true);

bool purposeMayContainPersonalData(String value) {
  final normalized = String.fromCharCodes(
    value.runes.map((rune) {
      if (rune >= 0xff01 && rune <= 0xff5e) return rune - 0xfee0;
      return rune;
    }),
  ).replaceAll(_formatCharacters, '');
  return _digits.hasMatch(normalized) ||
      _formattedIdentifier.hasMatch(normalized) ||
      _email.hasMatch(normalized);
}
