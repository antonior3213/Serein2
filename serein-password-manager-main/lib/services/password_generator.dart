import 'dart:math';

import 'package:flutter/services.dart';

class PasswordGenerator {
  PasswordGenerator._();

  static final Random _random = Random.secure();
  static List<String>? _words;

  static String randomPassword({
    int length = 24,
    bool lowercase = true,
    bool uppercase = true,
    bool digits = true,
    bool symbols = true,
  }) {
    if (length < 1 || length > 128) {
      throw ArgumentError.value(length, 'length', 'Debe estar entre 1 y 128.');
    }
    final classes = <String>[
      if (lowercase) 'abcdefghijkmnopqrstuvwxyz',
      if (uppercase) 'ABCDEFGHJKLMNPQRSTUVWXYZ',
      if (digits) '23456789',
      if (symbols) '!@#\$%^&*()-_=+[]{}:,.?',
    ];
    if (classes.isEmpty) {
      throw ArgumentError('Selecciona al menos un tipo de carácter.');
    }
    if (classes.length > length) {
      throw ArgumentError('La longitud es demasiado corta para las opciones.');
    }

    final pool = classes.join();
    final chars = <String>[
      for (final group in classes) group[_random.nextInt(group.length)],
      for (var i = classes.length; i < length; i++)
        pool[_random.nextInt(pool.length)],
    ];
    for (var i = chars.length - 1; i > 0; i--) {
      final j = _random.nextInt(i + 1);
      final temp = chars[i];
      chars[i] = chars[j];
      chars[j] = temp;
    }
    return chars.join();
  }

  static Future<String> passphrase(
      {int words = 6, String separator = '-'}) async {
    if (words < 6 || words > 20) {
      throw ArgumentError.value(words, 'words', 'Debe estar entre 6 y 20.');
    }
    final wordList = await _loadWords();
    return List.generate(
      words,
      (_) => wordList[_random.nextInt(wordList.length)],
    ).join(separator);
  }

  static Future<List<String>> _loadWords() async {
    final cached = _words;
    if (cached != null) return cached;
    final source = await rootBundle.loadString(
      'assets/wordlists/eff_large_wordlist.txt',
    );
    final words = source
        .split('\n')
        .where((line) => line.trim().isNotEmpty)
        .map((line) => line.split('\t').last.trim())
        .where((word) => word.isNotEmpty)
        .toList(growable: false);
    if (words.length != 7776) {
      throw StateError('La lista local de palabras no es válida.');
    }
    _words = words;
    return words;
  }

  static double randomEntropyBits({
    required int length,
    required bool lowercase,
    required bool uppercase,
    required bool digits,
    required bool symbols,
  }) {
    var size = 0;
    if (lowercase) size += 25;
    if (uppercase) size += 24;
    if (digits) size += 8;
    if (symbols) size += 22;
    return size < 2 ? 0 : length * (log(size) / ln2);
  }

  static double passphraseEntropyBits(int words) => words * (log(7776) / ln2);
}
