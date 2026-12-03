import 'package:flutter/material.dart';

/// Түс аттарын эки тилге (кыргызча/орусча) бириктирет.
/// Базада "кызыл", "Красный", "red" деп ар башка жазылса да — бир түс болот.
class ColorNames {
  ColorNames._();

  static const List<_Group> _groups = [
    _Group('navy', 'Кочкул көк', 'Тёмно-синий', Color(0xFF1A237E),
        ['кочкул көк', 'кочкул кок', 'тёмно-син', 'темно-син', 'тёмно син', 'темно син', 'navy']),
    _Group('orange', 'Кызгылт сары', 'Оранжевый', Color(0xFFFF9800),
        ['кызгылт сары', 'нарынж', 'оранж', 'orange']),
    _Group('silver', 'Күмүш', 'Серебряный', Color(0xFFC0C0C0),
        ['күмүш', 'кумуш', 'серебр', 'silver']),
    _Group('gold', 'Алтын', 'Золотой', Color(0xFFFFD700),
        ['алтын', 'золот', 'gold']),
    _Group('lightblue', 'Көгүлтүр', 'Голубой', Color(0xFF03A9F4),
        ['көгүлтүр', 'когултур', 'голуб', 'light blue']),
    _Group('red', 'Кызыл', 'Красный', Color(0xFFE53935),
        ['кызыл', 'красн', 'red']),
    _Group('blue', 'Көк', 'Синий', Color(0xFF1E88E5),
        ['көк', 'кок', 'син', 'blue']),
    _Group('green', 'Жашыл', 'Зелёный', Color(0xFF43A047),
        ['жашыл', 'зелен', 'зелён', 'green']),
    _Group('yellow', 'Сары', 'Жёлтый', Color(0xFFFDD835),
        ['сары', 'желт', 'жёлт', 'yellow']),
    _Group('black', 'Кара', 'Чёрный', Color(0xFF212121),
        ['кара', 'черн', 'чёрн', 'black']),
    _Group('white', 'Ак', 'Белый', Color(0xFFF5F5F5),
        ['ак', 'бел', 'white']),
    _Group('gray', 'Боз', 'Серый', Color(0xFF9E9E9E),
        ['боз', 'сер', 'gray', 'grey']),
    _Group('brown', 'Күрөң', 'Коричневый', Color(0xFF795548),
        ['күрөң', 'курон', 'корич', 'brown']),
    _Group('pink', 'Кызгылт', 'Розовый', Color(0xFFE91E63),
        ['кызгылт', 'розов', 'pink']),
    _Group('purple', 'Күлгүн', 'Фиолетовый', Color(0xFF9C27B0),
        ['күлгүн', 'кулгун', 'фиолет', 'сиреневый', 'purple']),
    _Group('beige', 'Бежевый', 'Бежевый', Color(0xFFF5DEB3),
        ['беж', 'beige']),
  ];

  static String _norm(String s) =>
      s.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  static _Group? _find(String raw) {
    final n = _norm(raw);
    if (n.isEmpty) return null;
    for (final g in _groups) {
      for (final a in g.aliases) {
        if (a == 'ак') {
          if (n == 'ак' || n.startsWith('ак ')) return g;
        } else if (n.startsWith(a)) {
          return g;
        }
      }
    }
    return null;
  }

  /// Түстүн бирдиктүү ачкычы (эки тилде тең бирдей). Тааныбаса — өзүнүн тексти.
  static String keyOf(String raw) => _find(raw)?.id ?? _norm(raw);

  /// Көрсөтүүчү ат — учурдагы тилге ылайык.
  static String label(String key, {required bool ru}) {
    for (final g in _groups) {
      if (g.id == key) return ru ? g.ru : g.ky;
    }
    if (key.isEmpty) return key;
    return key[0].toUpperCase() + key.substring(1);
  }

  /// Түстүн тегерекчесинин түсү (тааныбаса null).
  static Color? colorOf(String key) {
    for (final g in _groups) {
      if (g.id == key) return g.color;
    }
    return null;
  }
}

class _Group {
  final String id;
  final String ky;
  final String ru;
  final Color color;
  final List<String> aliases;
  const _Group(this.id, this.ky, this.ru, this.color, this.aliases);
}
