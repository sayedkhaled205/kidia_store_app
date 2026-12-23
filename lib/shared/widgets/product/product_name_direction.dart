import 'package:flutter/widgets.dart';

// Product names are merchant content. The surrounding app may use a
// different language. Skip leading sizes, punctuation and emoji.
final _letter = RegExp(r'\p{L}', unicode: true);
final _rtlLetter = RegExp(r'[\u0590-\u08ff\ufb1d-\ufdff\ufe70-\ufefc]');

TextDirection productNameDirection(String name, TextDirection fallback) {
  final first = _letter.firstMatch(name)?[0];
  if (first == null) return fallback;
  return _rtlLetter.hasMatch(first) ? TextDirection.rtl : TextDirection.ltr;
}
