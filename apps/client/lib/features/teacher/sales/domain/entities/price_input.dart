/// The teacher types whole Egyptian pounds; the server stores minor units.
const int minorPerPound = 100;

/// `int` column limit on the server is 2^31 - 1 minor units.
const int maxPriceDigits = 7;

/// Whole pounds typed by the teacher to minor units, or null when the text is
/// empty, not only digits, too long or not above zero. UX check only: the
/// server validates again (`invalid_input`).
int? poundsToMinor(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty || trimmed.length > maxPriceDigits) return null;
  if (!RegExp(r'^\d+$').hasMatch(trimmed)) return null;
  final pounds = int.parse(trimmed);
  return pounds > 0 ? pounds * minorPerPound : null;
}
