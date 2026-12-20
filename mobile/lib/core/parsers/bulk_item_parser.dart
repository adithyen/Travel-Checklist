class ParsedBulkItem {
  const ParsedBulkItem({
    required this.rawLine,
    required this.name,
    required this.quantity,
    required this.unit,
    required this.isAmbiguous,
  });

  final String rawLine;
  final String name;
  final double quantity;
  final String unit;
  final bool isAmbiguous;
}

class BulkItemParser {
  static final Map<String, String> _unitAliases = {
    'piece': 'pieces',
    'pieces': 'pieces',
    'pc': 'pieces',
    'pcs': 'pieces',
    'pair': 'pairs',
    'pairs': 'pairs',
    'packet': 'packets',
    'packets': 'packets',
    'pack': 'packets',
    'packs': 'packets',
    'pkt': 'packets',
    'pkts': 'packets',
    'bottle': 'bottles',
    'bottles': 'bottles',
    'g': 'g',
    'gm': 'g',
    'gms': 'g',
    'gram': 'g',
    'grams': 'g',
    'kg': 'kg',
    'kgs': 'kg',
    'kilogram': 'kg',
    'kilograms': 'kg',
    'ml': 'ml',
    'l': 'L',
    'litre': 'L',
    'litres': 'L',
    'liter': 'L',
    'liters': 'L',
    'set': 'sets',
    'sets': 'sets',
    'box': 'boxes',
    'boxes': 'boxes',
    'roll': 'rolls',
    'rolls': 'rolls',
  };

  static List<ParsedBulkItem> parse(String input) {
    final lines = input
        .split(RegExp(r'\r?\n|,|;'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    final results = <ParsedBulkItem>[];
    for (final raw in lines) {
      var cleaned = raw.replaceFirst(RegExp(r'^[-*•\[\]xX\s]+(?=[A-Za-z0-9])'), '').trim();
      if (cleaned.isEmpty) continue;

      final match = RegExp(
        r'^(\d+(?:\.\d+)?)\s*(?:x\s*)?(?:([a-zA-Z]+)\s+(?:of\s+)?)?(.+)$',
      ).firstMatch(cleaned);

      if (match != null) {
        final qty = double.tryParse(match.group(1) ?? '') ?? 1.0;
        final possibleUnit = match.group(2)?.toLowerCase();
        final rest = (match.group(3) ?? '').trim();

        if (possibleUnit != null && _unitAliases.containsKey(possibleUnit) && rest.isNotEmpty) {
          results.add(ParsedBulkItem(
            rawLine: raw,
            name: _capitalize(rest),
            quantity: qty > 0 ? qty : 1.0,
            unit: _unitAliases[possibleUnit]!,
            isAmbiguous: false,
          ));
          continue;
        }

        // Check if "2 T-shirts" where group(2) was part of the item name
        final fullName = possibleUnit != null ? '${match.group(2)} $rest' : rest;
        final inferredUnit = _inferUnitFromName(fullName);
        results.add(ParsedBulkItem(
          rawLine: raw,
          name: _capitalize(fullName.trim()),
          quantity: qty > 0 ? qty : 1.0,
          unit: inferredUnit,
          isAmbiguous: possibleUnit != null && !_unitAliases.containsKey(possibleUnit),
        ));
      } else {
        results.add(ParsedBulkItem(
          rawLine: raw,
          name: _capitalize(cleaned),
          quantity: 1.0,
          unit: _inferUnitFromName(cleaned),
          isAmbiguous: false,
        ));
      }
    }
    return results;
  }

  static String _inferUnitFromName(String name) {
    final lower = name.toLowerCase();
    if (lower.contains('sock') || lower.contains('shoe') || lower.contains('glove') || lower.contains('jean')) {
      return 'pairs';
    }
    if (lower.contains('noodle') || lower.contains('biscuit') || lower.contains('snack') || lower.contains('tissue')) {
      return 'packets';
    }
    if (lower.contains('water') || lower.contains('shampoo') || lower.contains('lotion')) {
      return 'bottles';
    }
    return 'pieces';
  }

  static String _capitalize(String text) {
    if (text.isEmpty) return text;
    return text[0].toUpperCase() + text.substring(1);
  }
}
