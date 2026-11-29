/// Describes how one table is synchronized with Supabase.
class SyncTable {
  const SyncTable(
    this.name, {
    this.boolColumns = const {},
    this.localOnlyColumns = const {},
    this.jsonColumns = const {},
    this.upload,
    this.ownerColumn = 'owner_id',
    this.parents = const {},
  });

  final String name;
  final Set<String> boolColumns;
  final Set<String> localOnlyColumns;

  /// Text columns that hold JSON locally but are `jsonb` on the server.
  final Set<String> jsonColumns;

  /// File upload configuration (rows that reference a file in Storage).
  final SyncUpload? upload;

  /// Column that holds the creator's user id (rewritten in guest migration).
  final String? ownerColumn;

  /// Foreign keys to other synced tables: column → parent table. A row is
  /// uploaded only after its parents, because the server refuses a child
  /// whose parent it doesn't have yet (RLS checks run before FK checks, so
  /// that refusal looks like a permission error).
  final Map<String, String> parents;
}

class SyncUpload {
  const SyncUpload({
    required this.bucket,
    this.localPathColumn = 'local_path',
    this.storagePathColumn = 'storage_path',
  });

  final String bucket;
  final String localPathColumn;
  final String storagePathColumn;
}

abstract final class StorageBuckets {
  static const itemImages = 'item-images';
  static const documents = 'documents';
  static const avatars = 'avatars';
}

/// Push order respects server foreign keys (parents before children).
const syncTables = <SyncTable>[
  SyncTable('profiles', ownerColumn: 'id'),
  SyncTable('homes'),
  SyncTable('rooms', ownerColumn: null, parents: {'home_id': 'homes'}),
  SyncTable(
    'storage_locations',
    boolColumns: {'fragile'},
    ownerColumn: null,
    parents: {'home_id': 'homes', 'room_id': 'rooms', 'parent_id': 'storage_locations'},
  ),
  SyncTable('categories'),
  SyncTable('tags'),
  SyncTable(
    'items',
    parents: {
      'home_id': 'homes',
      'room_id': 'rooms',
      'storage_location_id': 'storage_locations',
      'category_id': 'categories',
    },
  ),
  SyncTable('item_tags', ownerColumn: null, parents: {'item_id': 'items', 'tag_id': 'tags'}),
  SyncTable(
    'item_images',
    localOnlyColumns: {'local_path'},
    upload: SyncUpload(bucket: StorageBuckets.itemImages),
    parents: {'item_id': 'items', 'home_id': 'homes'},
  ),
  SyncTable('favorites', ownerColumn: 'user_id', parents: {'item_id': 'items'}),
  SyncTable(
    'item_history',
    jsonColumns: {'changes'},
    ownerColumn: 'actor_id',
    parents: {'item_id': 'items', 'home_id': 'homes'},
  ),
  SyncTable('reminders', boolColumns: {'is_done'}, ownerColumn: 'user_id', parents: {'item_id': 'items'}),
  SyncTable('qr_codes', parents: {'home_id': 'homes'}),
  SyncTable('loans', parents: {'item_id': 'items', 'home_id': 'homes'}),
  SyncTable('shopping_items', parents: {'item_id': 'items', 'category_id': 'categories', 'linked_item_id': 'items'}),
  SyncTable(
    'documents',
    localOnlyColumns: {'local_path'},
    upload: SyncUpload(bucket: StorageBuckets.documents),
    parents: {'item_id': 'items'},
  ),
  SyncTable('maintenance_tasks', parents: {'item_id': 'items'}),
  SyncTable('maintenance_logs', parents: {'task_id': 'maintenance_tasks'}),
  SyncTable('moving_tasks', boolColumns: {'is_done'}),
];

SyncTable syncTableNamed(String name) => syncTables.firstWhere((t) => t.name == name);
