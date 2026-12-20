import {
  boolean,
  doublePrecision,
  index,
  integer,
  pgTable,
  text,
  timestamp,
  uniqueIndex,
} from 'drizzle-orm/pg-core';

export const users = pgTable('users', {
  id: text('id').primaryKey(),
  email: text('email').notNull().unique(),
  name: text('name').notNull(),
  passwordHash: text('password_hash'),
  googleSub: text('google_sub').unique(),
  avatarUrl: text('avatar_url'),
  e2eeSalt: text('e2ee_salt'),
  e2eeVerifier: text('e2ee_verifier'),
  createdAt: timestamp('created_at', { withTimezone: true }).defaultNow().notNull(),
  updatedAt: timestamp('updated_at', { withTimezone: true }).defaultNow().notNull(),
});

export const encryptedVaults = pgTable('encrypted_vaults', {
  id: text('id').primaryKey(),
  userId: text('user_id')
    .notNull()
    .unique()
    .references(() => users.id, { onDelete: 'cascade' }),
  iv: text('iv').notNull(),
  ciphertext: text('ciphertext').notNull(),
  alg: text('alg').notNull().default('AES-256-GCM'),
  kdf: text('kdf').notNull().default('PBKDF2-SHA256-100000'),
  version: integer('version').notNull().default(1),
  updatedAt: timestamp('updated_at', { withTimezone: true }).defaultNow().notNull(),
});

export const journeys = pgTable(
  'journeys',
  {
    id: text('id').primaryKey(),
    ownerUserId: text('owner_user_id')
      .notNull()
      .references(() => users.id, { onDelete: 'cascade' }),
    name: text('name').notNull(),
    tripType: text('trip_type').notNull().default('vacation'),
    customTripType: text('custom_trip_type'),
    description: text('description'),
    startAt: timestamp('start_at', { withTimezone: true }).notNull(),
    expectedReturnAt: timestamp('expected_return_at', { withTimezone: true }),
    status: text('status').notNull().default('planning'),
    coverImagePath: text('cover_image_path'),
    notes: text('notes'),
    expenseTrackingEnabled: boolean('expense_tracking_enabled').notNull().default(true),
    budgetAmount: doublePrecision('budget_amount'),
    currency: text('currency').notNull().default('INR'),
    isShared: boolean('is_shared').notNull().default(false),
    version: integer('version').notNull().default(1),
    createdAt: timestamp('created_at', { withTimezone: true }).defaultNow().notNull(),
    updatedAt: timestamp('updated_at', { withTimezone: true }).defaultNow().notNull(),
    deletedAt: timestamp('deleted_at', { withTimezone: true }),
  },
  (t) => [index('journeys_owner_idx').on(t.ownerUserId, t.updatedAt)],
);

export const journeyDestinations = pgTable('journey_destinations', {
  id: text('id').primaryKey(),
  journeyId: text('journey_id')
    .notNull()
    .references(() => journeys.id, { onDelete: 'cascade' }),
  name: text('name').notNull(),
  accommodation: text('accommodation'),
  arrivalAt: timestamp('arrival_at', { withTimezone: true }),
  departureAt: timestamp('departure_at', { withTimezone: true }),
  notes: text('notes'),
  sortOrder: integer('sort_order').notNull().default(0),
  version: integer('version').notNull().default(1),
  createdAt: timestamp('created_at', { withTimezone: true }).defaultNow().notNull(),
  updatedAt: timestamp('updated_at', { withTimezone: true }).defaultNow().notNull(),
  deletedAt: timestamp('deleted_at', { withTimezone: true }),
});

export const travelCompanions = pgTable('travel_companions', {
  id: text('id').primaryKey(),
  journeyId: text('journey_id')
    .notNull()
    .references(() => journeys.id, { onDelete: 'cascade' }),
  name: text('name').notNull(),
  email: text('email'),
  role: text('role').notNull().default('companion'),
  phone: text('phone'),
  notes: text('notes'),
  version: integer('version').notNull().default(1),
  createdAt: timestamp('created_at', { withTimezone: true }).defaultNow().notNull(),
  updatedAt: timestamp('updated_at', { withTimezone: true }).defaultNow().notNull(),
  deletedAt: timestamp('deleted_at', { withTimezone: true }),
});

export const categories = pgTable('categories', {
  id: text('id').primaryKey(),
  userId: text('user_id').references(() => users.id, { onDelete: 'cascade' }),
  name: text('name').notNull(),
  iconKey: text('icon_key').notNull().default('category'),
  colorHex: text('color_hex').notNull().default('#94A3B8'),
  sortOrder: integer('sort_order').notNull().default(100),
  isDefault: boolean('is_default').notNull().default(false),
  version: integer('version').notNull().default(1),
  createdAt: timestamp('created_at', { withTimezone: true }).defaultNow().notNull(),
  updatedAt: timestamp('updated_at', { withTimezone: true }).defaultNow().notNull(),
  deletedAt: timestamp('deleted_at', { withTimezone: true }),
});

export const bags = pgTable('bags', {
  id: text('id').primaryKey(),
  journeyId: text('journey_id')
    .notNull()
    .references(() => journeys.id, { onDelete: 'cascade' }),
  name: text('name').notNull(),
  bagType: text('bag_type').notNull().default('Backpack'),
  emptyWeightGrams: doublePrecision('empty_weight_grams'),
  maxWeightGrams: doublePrecision('max_weight_grams'),
  isCabin: boolean('is_cabin').notNull().default(true),
  ownership: text('ownership').notNull().default('owned'),
  ownerName: text('owner_name'),
  status: text('status').notNull().default('ok'),
  photoPath: text('photo_path'),
  qrToken: text('qr_token').notNull(),
  notes: text('notes'),
  sortOrder: integer('sort_order').notNull().default(0),
  version: integer('version').notNull().default(1),
  createdAt: timestamp('created_at', { withTimezone: true }).defaultNow().notNull(),
  updatedAt: timestamp('updated_at', { withTimezone: true }).defaultNow().notNull(),
  deletedAt: timestamp('deleted_at', { withTimezone: true }),
});

export const compartments = pgTable('compartments', {
  id: text('id').primaryKey(),
  bagId: text('bag_id')
    .notNull()
    .references(() => bags.id, { onDelete: 'cascade' }),
  name: text('name').notNull(),
  sortOrder: integer('sort_order').notNull().default(0),
  version: integer('version').notNull().default(1),
  createdAt: timestamp('created_at', { withTimezone: true }).defaultNow().notNull(),
  updatedAt: timestamp('updated_at', { withTimezone: true }).defaultNow().notNull(),
  deletedAt: timestamp('deleted_at', { withTimezone: true }),
});

export const journeyItems = pgTable(
  'journey_items',
  {
    id: text('id').primaryKey(),
    journeyId: text('journey_id')
      .notNull()
      .references(() => journeys.id, { onDelete: 'cascade' }),
    name: text('name').notNull(),
    categoryId: text('category_id'),
    unit: text('unit').notNull().default('pieces'),
    itemType: text('item_type').notNull().default('reusable'),
    priority: text('priority').notNull().default('normal'),
    source: text('source').notNull().default('home'),
    returnRequirement: text('return_requirement').notNull().default('must_return'),
    ownerType: text('owner_type').notNull().default('self'),
    ownerName: text('owner_name'),
    isLastMinute: boolean('is_last_minute').notNull().default(false),
    isSharedGroupItem: boolean('is_shared_group_item').notNull().default(false),

    plannedQty: doublePrecision('planned_qty').notNull().default(1.0),
    packedOutboundQty: doublePrecision('packed_outbound_qty').notNull().default(0.0),
    acquiredQty: doublePrecision('acquired_qty').notNull().default(0.0),
    consumedQty: doublePrecision('consumed_qty').notNull().default(0.0),
    discardedQty: doublePrecision('discarded_qty').notNull().default(0.0),
    giftedQty: doublePrecision('gifted_qty').notNull().default(0.0),
    leftBehindQty: doublePrecision('left_behind_qty').notNull().default(0.0),
    returnedToOwnerQty: doublePrecision('returned_to_owner_qty').notNull().default(0.0),
    lostQty: doublePrecision('lost_qty').notNull().default(0.0),
    damagedQty: doublePrecision('damaged_qty').notNull().default(0.0),
    lentQty: doublePrecision('lent_qty').notNull().default(0.0),
    packedReturnQty: doublePrecision('packed_return_qty').notNull().default(0.0),
    verifiedHomeQty: doublePrecision('verified_home_qty').notNull().default(0.0),

    unitWeightGrams: doublePrecision('unit_weight_grams'),
    purchasePrice: doublePrecision('purchase_price'),
    currency: text('currency'),
    acquiredAt: timestamp('acquired_at', { withTimezone: true }),
    purchaseLocation: text('purchase_location'),
    merchant: text('merchant'),
    description: text('description'),
    notes: text('notes'),
    tagsJson: text('tags_json').notNull().default('[]'),
    libraryItemId: text('library_item_id'),
    sortOrder: integer('sort_order').notNull().default(0),

    version: integer('version').notNull().default(1),
    createdAt: timestamp('created_at', { withTimezone: true }).defaultNow().notNull(),
    updatedAt: timestamp('updated_at', { withTimezone: true }).defaultNow().notNull(),
    deletedAt: timestamp('deleted_at', { withTimezone: true }),
  },
  (t) => [index('journey_items_journey_idx').on(t.journeyId, t.updatedAt)],
);

export const itemAllocations = pgTable('item_allocations', {
  id: text('id').primaryKey(),
  journeyItemId: text('journey_item_id')
    .notNull()
    .references(() => journeyItems.id, { onDelete: 'cascade' }),
  bagId: text('bag_id')
    .notNull()
    .references(() => bags.id, { onDelete: 'cascade' }),
  compartmentId: text('compartment_id'),
  quantity: doublePrecision('quantity').notNull().default(1.0),
  version: integer('version').notNull().default(1),
  createdAt: timestamp('created_at', { withTimezone: true }).defaultNow().notNull(),
  updatedAt: timestamp('updated_at', { withTimezone: true }).defaultNow().notNull(),
  deletedAt: timestamp('deleted_at', { withTimezone: true }),
});

export const inventoryEvents = pgTable(
  'inventory_events',
  {
    id: text('id').primaryKey(),
    journeyId: text('journey_id')
      .notNull()
      .references(() => journeys.id, { onDelete: 'cascade' }),
    journeyItemId: text('journey_item_id')
      .notNull()
      .references(() => journeyItems.id, { onDelete: 'cascade' }),
    eventType: text('event_type').notNull(),
    quantityDelta: doublePrecision('quantity_delta').notNull().default(0.0),
    beforeSnapshotJson: text('before_snapshot_json'),
    afterSnapshotJson: text('after_snapshot_json'),
    note: text('note'),
    actorName: text('actor_name'),
    idempotencyKey: text('idempotency_key').notNull(),
    isReversed: boolean('is_reversed').notNull().default(false),
    occurredAt: timestamp('occurred_at', { withTimezone: true }).defaultNow().notNull(),
  },
  (t) => [uniqueIndex('inventory_events_idempotency_idx').on(t.idempotencyKey)],
);

export const checkpoints = pgTable('checkpoints', {
  id: text('id').primaryKey(),
  journeyId: text('journey_id')
    .notNull()
    .references(() => journeys.id, { onDelete: 'cascade' }),
  name: text('name').notNull(),
  location: text('location'),
  notes: text('notes'),
  scheduledAt: timestamp('scheduled_at', { withTimezone: true }),
  completedAt: timestamp('completed_at', { withTimezone: true }),
  totalExpectedItemsSnapshot: integer('total_expected_items_snapshot'),
  verifiedItemsSnapshot: integer('verified_items_snapshot'),
  missingItemsSnapshot: integer('missing_items_snapshot'),
  sortOrder: integer('sort_order').notNull().default(0),
  version: integer('version').notNull().default(1),
  createdAt: timestamp('created_at', { withTimezone: true }).defaultNow().notNull(),
  updatedAt: timestamp('updated_at', { withTimezone: true }).defaultNow().notNull(),
  deletedAt: timestamp('deleted_at', { withTimezone: true }),
});

export const checkpointVerifications = pgTable('checkpoint_verifications', {
  id: text('id').primaryKey(),
  checkpointId: text('checkpoint_id')
    .notNull()
    .references(() => checkpoints.id, { onDelete: 'cascade' }),
  journeyItemId: text('journey_item_id')
    .notNull()
    .references(() => journeyItems.id, { onDelete: 'cascade' }),
  itemNameSnapshot: text('item_name_snapshot').notNull(),
  expectedQtySnapshot: doublePrecision('expected_qty_snapshot').notNull(),
  verifiedQty: doublePrecision('verified_qty').notNull().default(0.0),
  status: text('status').notNull().default('pending'),
  note: text('note'),
  verifiedAt: timestamp('verified_at', { withTimezone: true }),
  version: integer('version').notNull().default(1),
  createdAt: timestamp('created_at', { withTimezone: true }).defaultNow().notNull(),
  updatedAt: timestamp('updated_at', { withTimezone: true }).defaultNow().notNull(),
  deletedAt: timestamp('deleted_at', { withTimezone: true }),
});

export const shoppingItems = pgTable('shopping_items', {
  id: text('id').primaryKey(),
  journeyId: text('journey_id')
    .notNull()
    .references(() => journeys.id, { onDelete: 'cascade' }),
  name: text('name').notNull(),
  categoryId: text('category_id'),
  quantity: doublePrecision('quantity').notNull().default(1.0),
  unit: text('unit').notNull().default('pieces'),
  estimatedPrice: doublePrecision('estimated_price'),
  currency: text('currency').notNull().default('INR'),
  deadlineAt: timestamp('deadline_at', { withTimezone: true }),
  assignedTo: text('assigned_to'),
  isPurchased: boolean('is_purchased').notNull().default(false),
  movedToPacking: boolean('moved_to_packing').notNull().default(false),
  linkedJourneyItemId: text('linked_journey_item_id'),
  notes: text('notes'),
  version: integer('version').notNull().default(1),
  createdAt: timestamp('created_at', { withTimezone: true }).defaultNow().notNull(),
  updatedAt: timestamp('updated_at', { withTimezone: true }).defaultNow().notNull(),
  deletedAt: timestamp('deleted_at', { withTimezone: true }),
});

export const journeyTasks = pgTable('journey_tasks', {
  id: text('id').primaryKey(),
  journeyId: text('journey_id')
    .notNull()
    .references(() => journeys.id, { onDelete: 'cascade' }),
  title: text('title').notNull(),
  phase: text('phase').notNull().default('pre_departure'),
  dueAt: timestamp('due_at', { withTimezone: true }),
  isCompleted: boolean('is_completed').notNull().default(false),
  completedAt: timestamp('completed_at', { withTimezone: true }),
  assignedTo: text('assigned_to'),
  notes: text('notes'),
  version: integer('version').notNull().default(1),
  createdAt: timestamp('created_at', { withTimezone: true }).defaultNow().notNull(),
  updatedAt: timestamp('updated_at', { withTimezone: true }).defaultNow().notNull(),
  deletedAt: timestamp('deleted_at', { withTimezone: true }),
});

export const expenses = pgTable('expenses', {
  id: text('id').primaryKey(),
  journeyId: text('journey_id')
    .notNull()
    .references(() => journeys.id, { onDelete: 'cascade' }),
  title: text('title').notNull(),
  category: text('category').notNull().default('Shopping'),
  phase: text('phase').notNull().default('during_travel'),
  amount: doublePrecision('amount').notNull(),
  quantity: doublePrecision('quantity').notNull().default(1.0),
  unitPrice: doublePrecision('unit_price'),
  discount: doublePrecision('discount').notNull().default(0.0),
  tax: doublePrecision('tax').notNull().default(0.0),
  currency: text('currency').notNull().default('INR'),
  paymentMethod: text('payment_method'),
  merchant: text('merchant'),
  linkedJourneyItemId: text('linked_journey_item_id'),
  linkedShoppingItemId: text('linked_shopping_item_id'),
  notes: text('notes'),
  spentAt: timestamp('spent_at', { withTimezone: true }).defaultNow().notNull(),
  version: integer('version').notNull().default(1),
  createdAt: timestamp('created_at', { withTimezone: true }).defaultNow().notNull(),
  updatedAt: timestamp('updated_at', { withTimezone: true }).defaultNow().notNull(),
  deletedAt: timestamp('deleted_at', { withTimezone: true }),
});

export const borrowRecords = pgTable('borrow_records', {
  id: text('id').primaryKey(),
  journeyId: text('journey_id')
    .notNull()
    .references(() => journeys.id, { onDelete: 'cascade' }),
  journeyItemId: text('journey_item_id')
    .notNull()
    .references(() => journeyItems.id, { onDelete: 'cascade' }),
  direction: text('direction').notNull(),
  personName: text('person_name').notNull(),
  quantity: doublePrecision('quantity').notNull().default(1.0),
  expectedReturnAt: timestamp('expected_return_at', { withTimezone: true }),
  currentHolder: text('current_holder'),
  lastLocation: text('last_location'),
  isSettled: boolean('is_settled').notNull().default(false),
  settledAt: timestamp('settled_at', { withTimezone: true }),
  notes: text('notes'),
  version: integer('version').notNull().default(1),
  createdAt: timestamp('created_at', { withTimezone: true }).defaultNow().notNull(),
  updatedAt: timestamp('updated_at', { withTimezone: true }).defaultNow().notNull(),
  deletedAt: timestamp('deleted_at', { withTimezone: true }),
});

export const libraryItems = pgTable('library_items', {
  id: text('id').primaryKey(),
  userId: text('user_id')
    .notNull()
    .references(() => users.id, { onDelete: 'cascade' }),
  name: text('name').notNull(),
  categoryId: text('category_id'),
  defaultQuantity: doublePrecision('default_quantity').notNull().default(1.0),
  unit: text('unit').notNull().default('pieces'),
  itemType: text('item_type').notNull().default('reusable'),
  priority: text('priority').notNull().default('normal'),
  returnRequirement: text('return_requirement').notNull().default('must_return'),
  isFavorite: boolean('is_favorite').notNull().default(false),
  defaultLastMinute: boolean('default_last_minute').notNull().default(false),
  unitWeightGrams: doublePrecision('unit_weight_grams'),
  associatedTripTypesJson: text('associated_trip_types_json').notNull().default('[]'),
  notes: text('notes'),
  lastUsedAt: timestamp('last_used_at', { withTimezone: true }),
  version: integer('version').notNull().default(1),
  createdAt: timestamp('created_at', { withTimezone: true }).defaultNow().notNull(),
  updatedAt: timestamp('updated_at', { withTimezone: true }).defaultNow().notNull(),
  deletedAt: timestamp('deleted_at', { withTimezone: true }),
});

export const templates = pgTable('templates', {
  id: text('id').primaryKey(),
  userId: text('user_id').references(() => users.id, { onDelete: 'cascade' }),
  name: text('name').notNull(),
  tripType: text('trip_type').notNull().default('custom'),
  description: text('description'),
  isBuiltIn: boolean('is_built_in').notNull().default(false),
  isShared: boolean('is_shared').notNull().default(false),
  version: integer('version').notNull().default(1),
  createdAt: timestamp('created_at', { withTimezone: true }).defaultNow().notNull(),
  updatedAt: timestamp('updated_at', { withTimezone: true }).defaultNow().notNull(),
  deletedAt: timestamp('deleted_at', { withTimezone: true }),
});

export const templateItems = pgTable('template_items', {
  id: text('id').primaryKey(),
  templateId: text('template_id')
    .notNull()
    .references(() => templates.id, { onDelete: 'cascade' }),
  name: text('name').notNull(),
  categoryId: text('category_id'),
  quantity: doublePrecision('quantity').notNull().default(1.0),
  unit: text('unit').notNull().default('pieces'),
  itemType: text('item_type').notNull().default('reusable'),
  priority: text('priority').notNull().default('normal'),
  returnRequirement: text('return_requirement').notNull().default('must_return'),
  isLastMinute: boolean('is_last_minute').notNull().default(false),
  sortOrder: integer('sort_order').notNull().default(0),
});

export const tripMemberships = pgTable(
  'trip_memberships',
  {
    id: text('id').primaryKey(),
    journeyId: text('journey_id')
      .notNull()
      .references(() => journeys.id, { onDelete: 'cascade' }),
    userId: text('user_id')
      .notNull()
      .references(() => users.id, { onDelete: 'cascade' }),
    role: text('role').notNull().default('contributor'), // owner, admin, contributor, viewer
    createdAt: timestamp('created_at', { withTimezone: true }).defaultNow().notNull(),
  },
  (t) => [uniqueIndex('trip_memberships_unique_idx').on(t.journeyId, t.userId)],
);

export const tripInvitations = pgTable('trip_invitations', {
  id: text('id').primaryKey(),
  journeyId: text('journey_id')
    .notNull()
    .references(() => journeys.id, { onDelete: 'cascade' }),
  token: text('token').notNull().unique(),
  role: text('role').notNull().default('contributor'),
  email: text('email'),
  invitedByUserId: text('invited_by_user_id')
    .notNull()
    .references(() => users.id, { onDelete: 'cascade' }),
  expiresAt: timestamp('expires_at', { withTimezone: true }).notNull(),
  acceptedByUserId: text('accepted_by_user_id').references(() => users.id),
  acceptedAt: timestamp('accepted_at', { withTimezone: true }),
  createdAt: timestamp('created_at', { withTimezone: true }).defaultNow().notNull(),
});

export const syncOutboxRecords = pgTable(
  'sync_outbox_records',
  {
    id: text('id').primaryKey(),
    userId: text('user_id')
      .notNull()
      .references(() => users.id, { onDelete: 'cascade' }),
    deviceId: text('device_id').notNull(),
    idempotencyKey: text('idempotency_key').notNull(),
    entityType: text('entity_type').notNull(),
    entityId: text('entity_id').notNull(),
    operation: text('operation').notNull(),
    processedAt: timestamp('processed_at', { withTimezone: true }).defaultNow().notNull(),
  },
  (t) => [uniqueIndex('sync_outbox_user_idem_idx').on(t.userId, t.idempotencyKey)],
);
