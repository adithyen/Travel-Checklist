class TemplateSeedItem {
  const TemplateSeedItem({
    required this.name,
    required this.categoryId,
    this.quantity = 1,
    this.unit = 'pieces',
    this.itemType = 'reusable',
    this.priority = 'normal',
    this.returnRequirement = 'must_return',
    this.isLastMinute = false,
  });

  final String name;
  final String categoryId;
  final double quantity;
  final String unit;
  final String itemType;
  final String priority;
  final String returnRequirement;
  final bool isLastMinute;
}

class TemplateSeed {
  const TemplateSeed({
    required this.id,
    required this.name,
    required this.tripType,
    required this.description,
    required this.items,
  });

  final String id;
  final String name;
  final String tripType;
  final String description;
  final List<TemplateSeedItem> items;
}

class TemplateSeeds {
  static const List<TemplateSeed> builtInTemplates = [
    TemplateSeed(
      id: 'tpl_college_iv',
      name: 'College IV Tour',
      tripType: 'iv_tour',
      description: 'Multi-stop industrial visit checklist for students with IDs, electronics, clothing, and bus snacks.',
      items: [
        TemplateSeedItem(name: 'College ID Card', categoryId: 'cat_documents', priority: 'essential', isLastMinute: true),
        TemplateSeedItem(name: 'IV Permission & Bonafide Letter', categoryId: 'cat_documents', priority: 'essential'),
        TemplateSeedItem(name: 'Smartphone & Charger', categoryId: 'cat_chargers', priority: 'essential', isLastMinute: true),
        TemplateSeedItem(name: 'Power Bank', categoryId: 'cat_electronics', priority: 'essential'),
        TemplateSeedItem(name: 'Extension Board / Multi-plug', categoryId: 'cat_chargers', priority: 'normal'),
        TemplateSeedItem(name: 'Earbuds / Headphones', categoryId: 'cat_entertainment', priority: 'normal'),
        TemplateSeedItem(name: 'Casual T-Shirts', categoryId: 'cat_clothing', quantity: 5, unit: 'pieces', priority: 'essential'),
        TemplateSeedItem(name: 'Formal Outfit (Industry Visit)', categoryId: 'cat_clothing', quantity: 1, unit: 'sets', priority: 'essential'),
        TemplateSeedItem(name: 'Jeans / Trousers', categoryId: 'cat_clothing', quantity: 2, unit: 'pairs', priority: 'essential'),
        TemplateSeedItem(name: 'Socks', categoryId: 'cat_clothing', quantity: 5, unit: 'pairs'),
        TemplateSeedItem(name: 'Walking Sneakers', categoryId: 'cat_footwear', quantity: 1, unit: 'pairs', priority: 'essential'),
        TemplateSeedItem(name: 'Toothbrush & Toothpaste', categoryId: 'cat_toiletries', unit: 'sets', priority: 'essential', isLastMinute: true),
        TemplateSeedItem(name: 'Motion Sickness & Pain Relief', categoryId: 'cat_first_aid', itemType: 'consumable', returnRequirement: 'optional'),
        TemplateSeedItem(name: 'Dry Snacks & Biscuits', categoryId: 'cat_food', quantity: 4, unit: 'packets', itemType: 'consumable', returnRequirement: 'not_required', priority: 'optional'),
        TemplateSeedItem(name: 'Reusable Water Bottle', categoryId: 'cat_food', unit: 'bottles', isLastMinute: true),
      ],
    ),
    TemplateSeed(
      id: 'tpl_winter',
      name: 'Winter Vacation',
      tripType: 'vacation',
      description: 'Cold-weather layering, thermals, gloves, moisturizer, and warm footwear.',
      items: [
        TemplateSeedItem(name: 'Heavy Winter Jacket', categoryId: 'cat_winter', priority: 'essential'),
        TemplateSeedItem(name: 'Thermal Innerwear', categoryId: 'cat_winter', quantity: 2, unit: 'pairs', priority: 'essential'),
        TemplateSeedItem(name: 'Woolen Sweater / Fleece', categoryId: 'cat_winter', quantity: 2, unit: 'pieces', priority: 'essential'),
        TemplateSeedItem(name: 'Woolen Gloves & Beanie', categoryId: 'cat_winter', unit: 'sets'),
        TemplateSeedItem(name: 'Woolen Socks', categoryId: 'cat_clothing', quantity: 4, unit: 'pairs'),
        TemplateSeedItem(name: 'Lip Balm & Moisturizer', categoryId: 'cat_personal_care', itemType: 'consumable', returnRequirement: 'optional'),
        TemplateSeedItem(name: 'Phone Charger', categoryId: 'cat_chargers', priority: 'essential', isLastMinute: true),
        TemplateSeedItem(name: 'Power Bank', categoryId: 'cat_electronics', priority: 'essential'),
      ],
    ),
    TemplateSeed(
      id: 'tpl_summer',
      name: 'Summer Vacation',
      tripType: 'vacation',
      description: 'Lightweight breathable clothing, sun protection, and hydration gear.',
      items: [
        TemplateSeedItem(name: 'Cotton T-Shirts', categoryId: 'cat_clothing', quantity: 4, unit: 'pieces', priority: 'essential'),
        TemplateSeedItem(name: 'Shorts', categoryId: 'cat_clothing', quantity: 2, unit: 'pairs'),
        TemplateSeedItem(name: 'Sunglasses', categoryId: 'cat_personal_care', priority: 'normal'),
        TemplateSeedItem(name: 'Sunscreen SPF 50', categoryId: 'cat_personal_care', itemType: 'consumable', returnRequirement: 'optional'),
        TemplateSeedItem(name: 'Cap / Sun Hat', categoryId: 'cat_clothing'),
        TemplateSeedItem(name: 'Electrolyte Sachets', categoryId: 'cat_first_aid', quantity: 4, unit: 'packets', itemType: 'consumable', returnRequirement: 'not_required'),
        TemplateSeedItem(name: 'Insulated Water Bottle', categoryId: 'cat_food', unit: 'bottles', isLastMinute: true),
      ],
    ),
    TemplateSeed(
      id: 'tpl_beach',
      name: 'Beach Travel',
      tripType: 'holiday',
      description: 'Swimwear, quick-dry towels, flip-flops, waterproof phone pouch, and sun care.',
      items: [
        TemplateSeedItem(name: 'Swimwear', categoryId: 'cat_clothing', quantity: 2, unit: 'sets', priority: 'essential'),
        TemplateSeedItem(name: 'Quick-Dry Beach Towel', categoryId: 'cat_toiletries', priority: 'essential'),
        TemplateSeedItem(name: 'Flip-Flops / Sandals', categoryId: 'cat_footwear', unit: 'pairs', priority: 'essential'),
        TemplateSeedItem(name: 'Waterproof Phone Pouch', categoryId: 'cat_electronics'),
        TemplateSeedItem(name: 'Sunscreen & Aloe Gel', categoryId: 'cat_personal_care', itemType: 'consumable', returnRequirement: 'optional'),
        TemplateSeedItem(name: 'Sunglasses', categoryId: 'cat_personal_care'),
      ],
    ),
    TemplateSeed(
      id: 'tpl_hill_station',
      name: 'Hill Station Travel',
      tripType: 'vacation',
      description: 'Layered clothing, rain protection, comfortable walking shoes, and motion relief.',
      items: [
        TemplateSeedItem(name: 'Windcheater / Light Jacket', categoryId: 'cat_winter', priority: 'essential'),
        TemplateSeedItem(name: 'Umbrella / Rain Poncho', categoryId: 'cat_rain', priority: 'normal'),
        TemplateSeedItem(name: 'Grip Walking Shoes', categoryId: 'cat_footwear', unit: 'pairs', priority: 'essential'),
        TemplateSeedItem(name: 'Motion Sickness Tablets', categoryId: 'cat_first_aid', itemType: 'consumable', returnRequirement: 'not_required'),
        TemplateSeedItem(name: 'Camera & Spare Battery', categoryId: 'cat_photography'),
      ],
    ),
    TemplateSeed(
      id: 'tpl_international',
      name: 'International Travel',
      tripType: 'international',
      description: 'Passports, visas, travel insurance, forex cards, and universal power adapters.',
      items: [
        TemplateSeedItem(name: 'Passport', categoryId: 'cat_documents', priority: 'essential', isLastMinute: true),
        TemplateSeedItem(name: 'Visa & Boarding Passes', categoryId: 'cat_documents', priority: 'essential'),
        TemplateSeedItem(name: 'Travel Insurance Policy', categoryId: 'cat_documents', priority: 'essential'),
        TemplateSeedItem(name: 'Forex Card & Local Cash', categoryId: 'cat_valuables', priority: 'essential', isLastMinute: true),
        TemplateSeedItem(name: 'Universal Travel Adapter', categoryId: 'cat_chargers', priority: 'essential'),
        TemplateSeedItem(name: 'Neck Pillow & Eye Mask', categoryId: 'cat_misc', unit: 'sets'),
        TemplateSeedItem(name: 'Luggage Padlock', categoryId: 'cat_valuables'),
      ],
    ),
    TemplateSeed(
      id: 'tpl_domestic',
      name: 'Domestic Travel',
      tripType: 'holiday',
      description: 'Standard domestic travel essentials for train, bus, or flight.',
      items: [
        TemplateSeedItem(name: 'Government Photo ID', categoryId: 'cat_documents', priority: 'essential', isLastMinute: true),
        TemplateSeedItem(name: 'Wallet & Payment Cards', categoryId: 'cat_valuables', priority: 'essential', isLastMinute: true),
        TemplateSeedItem(name: 'Phone Charger', categoryId: 'cat_chargers', priority: 'essential', isLastMinute: true),
        TemplateSeedItem(name: 'Daily Clothes', categoryId: 'cat_clothing', quantity: 3, unit: 'sets', priority: 'essential'),
        TemplateSeedItem(name: 'Toiletry Pouch', categoryId: 'cat_toiletries', unit: 'sets', priority: 'essential'),
      ],
    ),
    TemplateSeed(
      id: 'tpl_business',
      name: 'Business Trip',
      tripType: 'business',
      description: 'Work laptop, formal attire, badges, and travel chargers.',
      items: [
        TemplateSeedItem(name: 'Laptop & Charger', categoryId: 'cat_electronics', unit: 'sets', priority: 'essential', isLastMinute: true),
        TemplateSeedItem(name: 'Formal Shirts / Blouses', categoryId: 'cat_clothing', quantity: 3, unit: 'pieces', priority: 'essential'),
        TemplateSeedItem(name: 'Formal Trousers & Belt', categoryId: 'cat_clothing', quantity: 2, unit: 'sets', priority: 'essential'),
        TemplateSeedItem(name: 'Dress Shoes', categoryId: 'cat_footwear', unit: 'pairs', priority: 'essential'),
        TemplateSeedItem(name: 'Work ID / Access Badge', categoryId: 'cat_documents', priority: 'essential', isLastMinute: true),
        TemplateSeedItem(name: 'Notebook & Pen', categoryId: 'cat_misc'),
      ],
    ),
    TemplateSeed(
      id: 'tpl_camping',
      name: 'Camping',
      tripType: 'camping',
      description: 'Tent gear, sleeping bag, headlamp, insect repellent, and cooking basics.',
      items: [
        TemplateSeedItem(name: 'Tent & Pegs', categoryId: 'cat_trekking', unit: 'sets', priority: 'essential'),
        TemplateSeedItem(name: 'Sleeping Bag', categoryId: 'cat_trekking', priority: 'essential'),
        TemplateSeedItem(name: 'Headlamp / Flashlight', categoryId: 'cat_trekking', priority: 'essential'),
        TemplateSeedItem(name: 'Insect Repellent Spray', categoryId: 'cat_first_aid', itemType: 'consumable', returnRequirement: 'optional'),
        TemplateSeedItem(name: 'First Aid Kit', categoryId: 'cat_first_aid', priority: 'essential'),
        TemplateSeedItem(name: 'Power Bank', categoryId: 'cat_electronics', priority: 'essential'),
      ],
    ),
    TemplateSeed(
      id: 'tpl_trekking',
      name: 'Trekking',
      tripType: 'trekking',
      description: 'Trail footwear, trekking poles, quick-dry layers, hydration, and rain shell.',
      items: [
        TemplateSeedItem(name: 'Trekking Boots', categoryId: 'cat_footwear', unit: 'pairs', priority: 'essential'),
        TemplateSeedItem(name: 'Quick-Dry Trekking T-Shirts', categoryId: 'cat_clothing', quantity: 3, unit: 'pieces', priority: 'essential'),
        TemplateSeedItem(name: 'Trekking Poles', categoryId: 'cat_trekking', unit: 'pairs'),
        TemplateSeedItem(name: 'Rain Poncho / Shell', categoryId: 'cat_rain', priority: 'essential'),
        TemplateSeedItem(name: '2L Hydration Bottle / Bladder', categoryId: 'cat_food', unit: 'bottles', priority: 'essential'),
        TemplateSeedItem(name: 'Blister Plasters & Bandages', categoryId: 'cat_first_aid', itemType: 'consumable', returnRequirement: 'optional', priority: 'essential'),
      ],
    ),
    TemplateSeed(
      id: 'tpl_weekend',
      name: 'Weekend Travel',
      tripType: 'weekend',
      description: 'Compact 2-3 day getaway kit.',
      items: [
        TemplateSeedItem(name: 'Casual Outfits', categoryId: 'cat_clothing', quantity: 2, unit: 'sets', priority: 'essential'),
        TemplateSeedItem(name: 'Phone Charger', categoryId: 'cat_chargers', priority: 'essential', isLastMinute: true),
        TemplateSeedItem(name: 'Toothbrush & Face Wash', categoryId: 'cat_toiletries', unit: 'sets', priority: 'essential', isLastMinute: true),
        TemplateSeedItem(name: 'Sunglasses', categoryId: 'cat_personal_care'),
      ],
    ),
    TemplateSeed(
      id: 'tpl_family',
      name: 'Family Vacation',
      tripType: 'family',
      description: 'Shared family medicines, snacks, chargers, and travel documents.',
      items: [
        TemplateSeedItem(name: 'Family IDs & Bookings Folder', categoryId: 'cat_documents', priority: 'essential'),
        TemplateSeedItem(name: 'Multi-Port USB Charger', categoryId: 'cat_chargers', priority: 'essential'),
        TemplateSeedItem(name: 'Family Medicine Pouch', categoryId: 'cat_first_aid', priority: 'essential'),
        TemplateSeedItem(name: 'Wet Wipes & Sanitizer', categoryId: 'cat_toiletries', quantity: 2, unit: 'packets', itemType: 'consumable', returnRequirement: 'not_required'),
        TemplateSeedItem(name: 'Road Trip Snacks', categoryId: 'cat_food', quantity: 5, unit: 'packets', itemType: 'consumable', returnRequirement: 'not_required'),
      ],
    ),
    TemplateSeed(
      id: 'tpl_minimalist',
      name: 'Minimalist Travel',
      tripType: 'solo',
      description: 'One-bag ultralight packing list with only essentials.',
      items: [
        TemplateSeedItem(name: 'Merino / Quick-Dry T-Shirts', categoryId: 'cat_clothing', quantity: 2, unit: 'pieces', priority: 'essential'),
        TemplateSeedItem(name: 'Travel Pants', categoryId: 'cat_clothing', quantity: 1, unit: 'pairs', priority: 'essential'),
        TemplateSeedItem(name: 'GaN Multi-Device Charger', categoryId: 'cat_chargers', priority: 'essential', isLastMinute: true),
        TemplateSeedItem(name: 'Passport / ID & Card', categoryId: 'cat_documents', priority: 'essential', isLastMinute: true),
        TemplateSeedItem(name: 'Compact Toiletry Kit', categoryId: 'cat_toiletries', priority: 'essential'),
      ],
    ),
  ];

  static const List<TemplateSeedItem> starterLibraryItems = [
    TemplateSeedItem(name: 'Smartphone', categoryId: 'cat_electronics', priority: 'essential', isLastMinute: true),
    TemplateSeedItem(name: 'Power Bank', categoryId: 'cat_electronics', priority: 'essential'),
    TemplateSeedItem(name: 'Charging Adapter', categoryId: 'cat_chargers', priority: 'essential', isLastMinute: true),
    TemplateSeedItem(name: 'USB-C Cable', categoryId: 'cat_chargers', priority: 'essential', isLastMinute: true),
    TemplateSeedItem(name: 'Wallet', categoryId: 'cat_valuables', priority: 'essential', isLastMinute: true),
    TemplateSeedItem(name: 'ID Card', categoryId: 'cat_documents', priority: 'essential', isLastMinute: true),
    TemplateSeedItem(name: 'Earbuds', categoryId: 'cat_entertainment', priority: 'normal'),
    TemplateSeedItem(name: 'Toothbrush', categoryId: 'cat_toiletries', priority: 'essential', isLastMinute: true),
    TemplateSeedItem(name: 'Sunglasses', categoryId: 'cat_personal_care', priority: 'normal'),
    TemplateSeedItem(name: 'Water Bottle', categoryId: 'cat_food', unit: 'bottles', priority: 'normal', isLastMinute: true),
  ];
}
