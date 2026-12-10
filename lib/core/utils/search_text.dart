/// Normalizes text for user-facing search matching.
///
/// Keeps matching forgiving for both Arabic and English:
/// - lowercases Latin characters
/// - removes Arabic diacritics/tatweel
/// - normalizes common Arabic letter variants
String normalizeSearchText(String input) {
  return input
      .toLowerCase()
      .trim()
      .replaceAll(RegExp(r'[\u064B-\u065F\u0670\u0640]'), '')
      .replaceAll(RegExp('[إأآٱ]'), 'ا')
      .replaceAll('ة', 'ه')
      .replaceAll('ى', 'ي')
      .replaceAll('ؤ', 'و')
      .replaceAll('ئ', 'ي')
      .replaceAll(RegExp(r'\s+'), ' ');
}

/// Returns true when every query word appears in [haystack].
///
/// Both sides are normalized so Arabic/English search behaves consistently.
bool matchesSearchWords(String haystack, String query) {
  final normalizedHaystack = normalizeSearchText(haystack);
  final words = normalizeSearchText(query)
      .split(' ')
      .where((word) => word.isNotEmpty)
      .toList(growable: false);
  if (words.isEmpty) return true;
  return words.every(normalizedHaystack.contains);
}
