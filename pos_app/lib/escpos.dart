import 'dart:convert';

/// Minimale ESC/POS bonbouwer (80mm = 48 tekens, 58mm = 32 tekens).
class EscPos {
  final int width;
  final List<int> _b = [0x1B, 0x40]; // initialiseer
  EscPos({this.width = 42});

  static String _ascii(String s) {
    const map = {'é': 'e', 'è': 'e', 'ë': 'e', 'ï': 'i', 'ö': 'o', 'ü': 'u', 'á': 'a', 'à': 'a', 'ó': 'o', '€': 'EUR'};
    final sb = StringBuffer();
    for (final r in s.runes) {
      final c = String.fromCharCode(r);
      sb.write(map[c] ?? (r < 128 ? c : '?'));
    }
    return sb.toString();
  }

  void align(int a) => _b.addAll([0x1B, 0x61, a]); // 0 links, 1 midden, 2 rechts
  void bold(bool on) => _b.addAll([0x1B, 0x45, on ? 1 : 0]);
  void big(bool on) => _b.addAll([0x1D, 0x21, on ? 0x11 : 0x00]);
  void text(String s) => _b.addAll(latin1.encode(_ascii(s)) + [0x0A]);
  void line() => text('-' * width);

  /// Links uitgelijnde naam, rechts uitgelijnd bedrag.
  void row(String left, String right) {
    final l = _ascii(left);
    final r = _ascii(right);
    final space = width - l.length - r.length;
    text(space >= 1 ? l + ' ' * space : '${l.substring(0, (width - r.length - 1).clamp(0, l.length))} $r');
  }

  void feedAndCut() => _b.addAll([0x0A, 0x0A, 0x0A, 0x1D, 0x56, 0x42, 0x00]);
  void openDrawer() => _b.addAll([0x1B, 0x70, 0x00, 0x19, 0xFA]);

  List<int> get bytes => List.unmodifiable(_b);
}
