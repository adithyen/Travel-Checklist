export const TRIP_TYPES = [
  { key: 'iv_tour', label: 'College IV Tour' },
  { key: 'vacation', label: 'Vacation' },
  { key: 'holiday', label: 'Holiday' },
  { key: 'family', label: 'Family Trip' },
  { key: 'solo', label: 'Solo Trip' },
  { key: 'business', label: 'Business Trip' },
  { key: 'trekking', label: 'Trekking' },
  { key: 'camping', label: 'Camping' },
  { key: 'religious', label: 'Religious Trip' },
  { key: 'educational', label: 'Educational Tour' },
  { key: 'weekend', label: 'Weekend Trip' },
  { key: 'international', label: 'International' },
  { key: 'custom', label: 'Custom' },
] as const;

export const DEFAULT_CATEGORIES = [
  { id: 'cat_clothing', name: 'Clothing' },
  { id: 'cat_footwear', name: 'Footwear' },
  { id: 'cat_electronics', name: 'Electronics' },
  { id: 'cat_chargers', name: 'Chargers & Accessories' },
  { id: 'cat_toiletries', name: 'Toiletries' },
  { id: 'cat_personal_care', name: 'Personal Care' },
  { id: 'cat_first_aid', name: 'First Aid & Medicines' },
  { id: 'cat_documents', name: 'Travel Documents' },
  { id: 'cat_food', name: 'Food & Drinks' },
  { id: 'cat_winter', name: 'Winter Accessories' },
  { id: 'cat_rain', name: 'Rain Protection' },
  { id: 'cat_trekking', name: 'Trekking Equipment' },
  { id: 'cat_photography', name: 'Photography Equipment' },
  { id: 'cat_entertainment', name: 'Entertainment' },
  { id: 'cat_souvenirs', name: 'Souvenirs' },
  { id: 'cat_emergency', name: 'Emergency Items' },
  { id: 'cat_valuables', name: 'Valuables' },
  { id: 'cat_misc', name: 'Miscellaneous' },
] as const;

export const UNITS = [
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
] as const;

export const ACQUISITION_SOURCES = [
  { key: 'purchased', label: 'Purchased' },
  { key: 'gift', label: 'Gift Received' },
  { key: 'borrowed', label: 'Borrowed' },
  { key: 'complimentary', label: 'Complimentary' },
  { key: 'souvenir', label: 'Souvenir' },
  { key: 'food_drink', label: 'Food & Drink' },
  { key: 'replacement', label: 'Replacement' },
  { key: 'custom', label: 'Custom' },
] as const;

export const BUILT_IN_TEMPLATES = [
  {
    id: 'tpl_college_iv',
    name: 'College IV Tour',
    tripType: 'iv_tour',
    items: [
      { name: 'College ID Card', categoryId: 'cat_documents', quantity: 1, unit: 'pieces', priority: 'essential', isLastMinute: true },
      { name: 'IV Permission Letter', categoryId: 'cat_documents', quantity: 1, unit: 'pieces', priority: 'essential', isLastMinute: false },
      { name: 'Power Bank', categoryId: 'cat_electronics', quantity: 1, unit: 'pieces', priority: 'essential', isLastMinute: false },
      { name: 'Phone Charger', categoryId: 'cat_chargers', quantity: 1, unit: 'pieces', priority: 'essential', isLastMinute: true },
      { name: 'Extension Board', categoryId: 'cat_chargers', quantity: 1, unit: 'pieces', priority: 'normal', isLastMinute: false },
      { name: 'Casual T-Shirts', categoryId: 'cat_clothing', quantity: 5, unit: 'pieces', priority: 'essential', isLastMinute: false },
      { name: 'Socks', categoryId: 'cat_clothing', quantity: 5, unit: 'pairs', priority: 'normal', isLastMinute: false },
      { name: 'Dry Snacks', categoryId: 'cat_food', quantity: 4, unit: 'packets', priority: 'optional', isLastMinute: false },
    ],
  },
  {
    id: 'tpl_vacation',
    name: 'Vacation Essentials',
    tripType: 'vacation',
    items: [
      { name: 'Government Photo ID', categoryId: 'cat_documents', quantity: 1, unit: 'pieces', priority: 'essential', isLastMinute: true },
      { name: 'Phone Charger', categoryId: 'cat_chargers', quantity: 1, unit: 'pieces', priority: 'essential', isLastMinute: true },
      { name: 'Outfits', categoryId: 'cat_clothing', quantity: 4, unit: 'sets', priority: 'essential', isLastMinute: false },
      { name: 'Sunglasses', categoryId: 'cat_personal_care', quantity: 1, unit: 'pieces', priority: 'normal', isLastMinute: false },
      { name: 'Toiletry Pouch', categoryId: 'cat_toiletries', quantity: 1, unit: 'sets', priority: 'essential', isLastMinute: false },
    ],
  },
  {
    id: 'tpl_trekking',
    name: 'Trekking & Camping',
    tripType: 'trekking',
    items: [
      { name: 'Trekking Boots', categoryId: 'cat_footwear', quantity: 1, unit: 'pairs', priority: 'essential', isLastMinute: false },
      { name: 'Rain Poncho', categoryId: 'cat_rain', quantity: 1, unit: 'pieces', priority: 'essential', isLastMinute: false },
      { name: 'Headlamp / Torch', categoryId: 'cat_trekking', quantity: 1, unit: 'pieces', priority: 'essential', isLastMinute: false },
      { name: 'First Aid Kit', categoryId: 'cat_first_aid', quantity: 1, unit: 'sets', priority: 'essential', isLastMinute: false },
      { name: 'Hydration Bottle', categoryId: 'cat_food', quantity: 1, unit: 'bottles', priority: 'essential', isLastMinute: true },
    ],
  },
];
