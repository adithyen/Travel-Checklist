import 'dart:math' as math;

class PackingSuggestion {
  const PackingSuggestion({
    required this.name,
    required this.categoryId,
    required this.quantity,
    required this.unit,
    required this.priority,
    required this.itemType,
    required this.returnRequirement,
    required this.isLastMinute,
    required this.reason,
  });

  final String name;
  final String categoryId;
  final double quantity;
  final String unit;
  final String priority;
  final String itemType;
  final String returnRequirement;
  final bool isLastMinute;
  final String reason;
}

class SmartPackingRules {
  static List<PackingSuggestion> suggest({
    required String tripType,
    required int durationDays,
    required Set<String> existingItemNamesLower,
    String? destinationHint,
  }) {
    final days = math.max(1, durationDays);
    final clothesQty = math.min(days + 1, 10).toDouble();
    final socksQty = math.min(days + 1, 12).toDouble();
    final candidates = <PackingSuggestion>[
      PackingSuggestion(
        name: 'T-Shirts / Tops',
        categoryId: 'cat_clothing',
        quantity: clothesQty,
        unit: 'pieces',
        priority: 'essential',
        itemType: 'reusable',
        returnRequirement: 'must_return',
        isLastMinute: false,
        reason: 'Suggested for a $days-day trip',
      ),
      PackingSuggestion(
        name: 'Socks',
        categoryId: 'cat_clothing',
        quantity: socksQty,
        unit: 'pairs',
        priority: 'normal',
        itemType: 'reusable',
        returnRequirement: 'must_return',
        isLastMinute: false,
        reason: '1 pair per day + 1 spare',
      ),
      const PackingSuggestion(
        name: 'Phone Charger & Cable',
        categoryId: 'cat_chargers',
        quantity: 1,
        unit: 'pieces',
        priority: 'essential',
        itemType: 'reusable',
        returnRequirement: 'must_return',
        isLastMinute: true,
        reason: 'Core travel essential',
      ),
      const PackingSuggestion(
        name: 'Power Bank',
        categoryId: 'cat_electronics',
        quantity: 1,
        unit: 'pieces',
        priority: 'essential',
        itemType: 'reusable',
        returnRequirement: 'must_return',
        isLastMinute: false,
        reason: 'Keep devices charged in transit',
      ),
      const PackingSuggestion(
        name: 'ID Card / Gov ID',
        categoryId: 'cat_documents',
        quantity: 1,
        unit: 'pieces',
        priority: 'essential',
        itemType: 'reusable',
        returnRequirement: 'must_return',
        isLastMinute: true,
        reason: 'Required for check-in & transit',
      ),
      const PackingSuggestion(
        name: 'Toothbrush & Toothpaste',
        categoryId: 'cat_toiletries',
        quantity: 1,
        unit: 'sets',
        priority: 'essential',
        itemType: 'reusable',
        returnRequirement: 'must_return',
        isLastMinute: true,
        reason: 'Daily hygiene essential',
      ),
      const PackingSuggestion(
        name: 'Basic First Aid & Pain Reliever',
        categoryId: 'cat_first_aid',
        quantity: 1,
        unit: 'sets',
        priority: 'essential',
        itemType: 'consumable',
        returnRequirement: 'optional',
        isLastMinute: false,
        reason: 'Recommended safety kit',
      ),
      const PackingSuggestion(
        name: 'Reusable Water Bottle',
        categoryId: 'cat_food',
        quantity: 1,
        unit: 'bottles',
        priority: 'normal',
        itemType: 'reusable',
        returnRequirement: 'must_return',
        isLastMinute: true,
        reason: 'Stay hydrated during transit',
      ),
    ];

    if (tripType == 'iv_tour' || tripType == 'educational') {
      candidates.addAll(const [
        PackingSuggestion(
          name: 'College ID & Permission Letter',
          categoryId: 'cat_documents',
          quantity: 1,
          unit: 'pieces',
          priority: 'essential',
          itemType: 'reusable',
          returnRequirement: 'must_return',
          isLastMinute: false,
          reason: 'Required for College IV / educational tour',
        ),
        PackingSuggestion(
          name: 'Extension Board / Multi-plug',
          categoryId: 'cat_chargers',
          quantity: 1,
          unit: 'pieces',
          priority: 'normal',
          itemType: 'reusable',
          returnRequirement: 'must_return',
          isLastMinute: false,
          reason: 'Helpful in shared hotel rooms',
        ),
        PackingSuggestion(
          name: 'Travel Snacks & Biscuits',
          categoryId: 'cat_food',
          quantity: 3,
          unit: 'packets',
          priority: 'optional',
          itemType: 'consumable',
          returnRequirement: 'not_required',
          isLastMinute: false,
          reason: 'Bus/train journey snacks',
        ),
      ]);
    }

    if (tripType == 'international') {
      candidates.addAll(const [
        PackingSuggestion(
          name: 'Passport & Visa Copies',
          categoryId: 'cat_documents',
          quantity: 1,
          unit: 'sets',
          priority: 'essential',
          itemType: 'reusable',
          returnRequirement: 'must_return',
          isLastMinute: false,
          reason: 'Mandatory for international travel',
        ),
        PackingSuggestion(
          name: 'Universal Travel Adapter',
          categoryId: 'cat_chargers',
          quantity: 1,
          unit: 'pieces',
          priority: 'essential',
          itemType: 'reusable',
          returnRequirement: 'must_return',
          isLastMinute: false,
          reason: 'Matches foreign socket standards',
        ),
      ]);
    }

    if (tripType == 'trekking' || tripType == 'camping') {
      candidates.addAll(const [
        PackingSuggestion(
          name: 'Trekking Shoes',
          categoryId: 'cat_footwear',
          quantity: 1,
          unit: 'pairs',
          priority: 'essential',
          itemType: 'reusable',
          returnRequirement: 'must_return',
          isLastMinute: false,
          reason: 'Essential grip & ankle support',
        ),
        PackingSuggestion(
          name: 'Headlamp / Torch',
          categoryId: 'cat_trekking',
          quantity: 1,
          unit: 'pieces',
          priority: 'essential',
          itemType: 'reusable',
          returnRequirement: 'must_return',
          isLastMinute: false,
          reason: 'Night visibility on trails & camp',
        ),
        PackingSuggestion(
          name: 'Rain Poncho',
          categoryId: 'cat_rain',
          quantity: 1,
          unit: 'pieces',
          priority: 'normal',
          itemType: 'reusable',
          returnRequirement: 'must_return',
          isLastMinute: false,
          reason: 'Weather protection outdoors',
        ),
      ]);
    }

    final hint = (destinationHint ?? '').toLowerCase();
    if (hint.contains('winter') ||
        hint.contains('hill') ||
        hint.contains('manali') ||
        hint.contains('kashmir') ||
        hint.contains('shimla') ||
        hint.contains('ooty')) {
      candidates.addAll(const [
        PackingSuggestion(
          name: 'Winter Jacket',
          categoryId: 'cat_winter',
          quantity: 1,
          unit: 'pieces',
          priority: 'essential',
          itemType: 'reusable',
          returnRequirement: 'must_return',
          isLastMinute: false,
          reason: 'Cold destination detected',
        ),
        PackingSuggestion(
          name: 'Thermal Innerwear',
          categoryId: 'cat_winter',
          quantity: 2,
          unit: 'pairs',
          priority: 'essential',
          itemType: 'reusable',
          returnRequirement: 'must_return',
          isLastMinute: false,
          reason: 'Cold weather layering',
        ),
      ]);
    }

    if (tripType == 'business') {
      candidates.addAll(const [
        PackingSuggestion(
          name: 'Laptop & Charger',
          categoryId: 'cat_electronics',
          quantity: 1,
          unit: 'sets',
          priority: 'essential',
          itemType: 'reusable',
          returnRequirement: 'must_return',
          isLastMinute: true,
          reason: 'Business trip work setup',
        ),
        PackingSuggestion(
          name: 'Formal Wear',
          categoryId: 'cat_clothing',
          quantity: 2,
          unit: 'sets',
          priority: 'essential',
          itemType: 'reusable',
          returnRequirement: 'must_return',
          isLastMinute: false,
          reason: 'Meetings and client visits',
        ),
      ]);
    }

    return candidates
        .where((s) => !existingItemNamesLower.contains(s.name.toLowerCase()))
        .toList();
  }
}
