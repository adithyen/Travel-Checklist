import 'package:flutter/material.dart';

class TripTypeInfo {
  const TripTypeInfo({
    required this.key,
    required this.label,
    required this.icon,
  });

  final String key;
  final String label;
  final IconData icon;
}

class DefaultCategorySeed {
  const DefaultCategorySeed({
    required this.id,
    required this.name,
    required this.iconKey,
    required this.colorHex,
    required this.sortOrder,
  });

  final String id;
  final String name;
  final String iconKey;
  final String colorHex;
  final int sortOrder;
}

class AppConstants {
  static const List<TripTypeInfo> tripTypes = [
    TripTypeInfo(key: 'iv_tour', label: 'College IV Tour', icon: Icons.directions_bus_rounded),
    TripTypeInfo(key: 'vacation', label: 'Vacation', icon: Icons.beach_access_rounded),
    TripTypeInfo(key: 'holiday', label: 'Holiday', icon: Icons.flight_takeoff_rounded),
    TripTypeInfo(key: 'family', label: 'Family Trip', icon: Icons.family_restroom_rounded),
    TripTypeInfo(key: 'solo', label: 'Solo Trip', icon: Icons.person_pin_circle_rounded),
    TripTypeInfo(key: 'business', label: 'Business Trip', icon: Icons.work_outline_rounded),
    TripTypeInfo(key: 'trekking', label: 'Trekking', icon: Icons.hiking_rounded),
    TripTypeInfo(key: 'camping', label: 'Camping', icon: Icons.cabin_rounded),
    TripTypeInfo(key: 'religious', label: 'Religious Trip', icon: Icons.temple_hindu_rounded),
    TripTypeInfo(key: 'educational', label: 'Educational Tour', icon: Icons.school_rounded),
    TripTypeInfo(key: 'weekend', label: 'Weekend Trip', icon: Icons.weekend_rounded),
    TripTypeInfo(key: 'international', label: 'International', icon: Icons.public_rounded),
    TripTypeInfo(key: 'custom', label: 'Custom', icon: Icons.tune_rounded),
  ];

  static const List<String> tripStatuses = [
    'planning',
    'upcoming',
    'ongoing',
    'completed',
    'cancelled',
    'archived',
  ];

  static const List<String> itemTypes = [
    'reusable',
    'consumable',
    'disposable',
    'custom',
  ];

  static const List<String> priorities = [
    'essential',
    'normal',
    'optional',
  ];

  static const List<String> acquisitionSources = [
    'purchased',
    'gift',
    'borrowed',
    'complimentary',
    'souvenir',
    'food_drink',
    'replacement',
    'custom',
  ];

  static const List<String> returnRequirements = [
    'must_return',
    'optional',
    'not_required',
  ];

  static const List<String> units = [
    'pieces',
    'pairs',
    'packets',
    'bottles',
    'g',
    'kg',
    'ml',
    'L',
    'sets',
    'boxes',
    'rolls',
  ];

  static const List<String> bagTypes = [
    'Main Suitcase',
    'Cabin Trolley',
    'Backpack',
    'Laptop Bag',
    'Handbag',
    'Toiletry Pouch',
    'Shopping Bag',
    'Camera Bag',
    'Custom',
  ];

  static const List<String> checkpointPresets = [
    'Before leaving home',
    'After reaching destination',
    'Before checking out of hotel',
    'Before boarding train',
    'Before boarding flight',
    'Before leaving bus',
    'Before changing accommodation',
    'Before starting return journey',
    'After arriving home',
  ];

  static const List<DefaultCategorySeed> defaultCategories = [
    DefaultCategorySeed(id: 'cat_clothing', name: 'Clothing', iconKey: 'checkroom', colorHex: '#4F7CAC', sortOrder: 1),
    DefaultCategorySeed(id: 'cat_footwear', name: 'Footwear', iconKey: 'ice_skating', colorHex: '#6B7280', sortOrder: 2),
    DefaultCategorySeed(id: 'cat_electronics', name: 'Electronics', iconKey: 'devices', colorHex: '#00A8E8', sortOrder: 3),
    DefaultCategorySeed(id: 'cat_chargers', name: 'Chargers & Accessories', iconKey: 'cable', colorHex: '#38BDF8', sortOrder: 4),
    DefaultCategorySeed(id: 'cat_toiletries', name: 'Toiletries', iconKey: 'clean_hands', colorHex: '#14B8A6', sortOrder: 5),
    DefaultCategorySeed(id: 'cat_personal_care', name: 'Personal Care', iconKey: 'spa', colorHex: '#2DD4BF', sortOrder: 6),
    DefaultCategorySeed(id: 'cat_first_aid', name: 'First Aid & Medicines', iconKey: 'medical_services', colorHex: '#EF4444', sortOrder: 7),
    DefaultCategorySeed(id: 'cat_documents', name: 'Travel Documents', iconKey: 'badge', colorHex: '#F59E0B', sortOrder: 8),
    DefaultCategorySeed(id: 'cat_food', name: 'Food & Drinks', iconKey: 'fastfood', colorHex: '#F97316', sortOrder: 9),
    DefaultCategorySeed(id: 'cat_winter', name: 'Winter Accessories', iconKey: 'ac_unit', colorHex: '#60A5FA', sortOrder: 10),
    DefaultCategorySeed(id: 'cat_rain', name: 'Rain Protection', iconKey: 'umbrella', colorHex: '#3B82F6', sortOrder: 11),
    DefaultCategorySeed(id: 'cat_trekking', name: 'Trekking Equipment', iconKey: 'hiking', colorHex: '#10B981', sortOrder: 12),
    DefaultCategorySeed(id: 'cat_photography', name: 'Photography Equipment', iconKey: 'photo_camera', colorHex: '#8B5CF6', sortOrder: 13),
    DefaultCategorySeed(id: 'cat_entertainment', name: 'Entertainment', iconKey: 'headphones', colorHex: '#EC4899', sortOrder: 14),
    DefaultCategorySeed(id: 'cat_souvenirs', name: 'Souvenirs', iconKey: 'card_giftcard', colorHex: '#A855F7', sortOrder: 15),
    DefaultCategorySeed(id: 'cat_emergency', name: 'Emergency Items', iconKey: 'warning_amber', colorHex: '#DC2626', sortOrder: 16),
    DefaultCategorySeed(id: 'cat_valuables', name: 'Valuables', iconKey: 'diamond', colorHex: '#EAB308', sortOrder: 17),
    DefaultCategorySeed(id: 'cat_misc', name: 'Miscellaneous', iconKey: 'category', colorHex: '#94A3B8', sortOrder: 18),
  ];

  static IconData iconFromKey(String key) {
    switch (key) {
      case 'checkroom':
        return Icons.checkroom_rounded;
      case 'ice_skating':
        return Icons.hiking_rounded;
      case 'devices':
        return Icons.devices_rounded;
      case 'cable':
        return Icons.cable_rounded;
      case 'clean_hands':
        return Icons.clean_hands_rounded;
      case 'spa':
        return Icons.spa_rounded;
      case 'medical_services':
        return Icons.medical_services_rounded;
      case 'badge':
        return Icons.badge_rounded;
      case 'fastfood':
        return Icons.fastfood_rounded;
      case 'ac_unit':
        return Icons.ac_unit_rounded;
      case 'umbrella':
        return Icons.umbrella_rounded;
      case 'hiking':
        return Icons.terrain_rounded;
      case 'photo_camera':
        return Icons.photo_camera_rounded;
      case 'headphones':
        return Icons.headphones_rounded;
      case 'card_giftcard':
        return Icons.card_giftcard_rounded;
      case 'warning_amber':
        return Icons.warning_amber_rounded;
      case 'diamond':
        return Icons.diamond_rounded;
      default:
        return Icons.category_rounded;
    }
  }

  static String tripTypeLabel(String key, {String? customLabel}) {
    if (key == 'custom' && customLabel != null && customLabel.trim().isNotEmpty) {
      return customLabel.trim();
    }
    return tripTypes.firstWhere(
      (t) => t.key == key,
      orElse: () => tripTypes.last,
    ).label;
  }

  static IconData tripTypeIcon(String key) {
    return tripTypes.firstWhere(
      (t) => t.key == key,
      orElse: () => tripTypes.last,
    ).icon;
  }

  static String sourceLabel(String source) {
    switch (source) {
      case 'home':
        return 'From Home';
      case 'purchased':
        return 'Purchased';
      case 'gift':
        return 'Gift Received';
      case 'borrowed':
        return 'Borrowed';
      case 'complimentary':
        return 'Complimentary';
      case 'souvenir':
        return 'Souvenir';
      case 'food_drink':
        return 'Food & Drink';
      case 'replacement':
        return 'Replacement';
      default:
        return 'Custom';
    }
  }
}
