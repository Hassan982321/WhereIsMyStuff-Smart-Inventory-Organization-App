import '../../locations/domain/location_index.dart';

/// Item conditions.
abstract final class ItemConditions {
  static const all = ['new', 'good', 'fair', 'poor', 'broken'];
  static String label(String c) => switch (c) {
        'new' => 'New',
        'good' => 'Good',
        'fair' => 'Fair',
        'poor' => 'Poor',
        'broken' => 'Broken',
        _ => c,
      };
}

/// A photo or attachment to add when saving an item.
class NewImage {
  const NewImage({required this.localPath, this.kind = 'photo', this.bytes, this.width, this.height});
  final String localPath;

  /// photo | receipt | warranty
  final String kind;
  final int? bytes;
  final int? width;
  final int? height;
}

/// Form state for creating or editing an item.
class ItemDraft {
  ItemDraft({
    this.id,
    this.name = '',
    this.description,
    this.categoryId,
    this.place = const ItemPlace.none(),
    this.quantity = 1,
    this.condition = 'good',
    this.purchaseDate,
    this.purchasePrice,
    this.currency,
    this.serialNumber,
    this.warrantyExpiresOn,
    this.expiresOn,
    this.notes,
    this.tags = const [],
    this.favorite = false,
    this.newImages = const [],
    this.removedImageIds = const [],
  });

  final String? id;
  final String name;
  final String? description;
  final String? categoryId;
  final ItemPlace place;
  final int quantity;
  final String condition;
  final DateTime? purchaseDate;
  final double? purchasePrice;
  final String? currency;
  final String? serialNumber;
  final DateTime? warrantyExpiresOn;
  final DateTime? expiresOn;
  final String? notes;
  final List<String> tags;
  final bool favorite;
  final List<NewImage> newImages;
  final List<String> removedImageIds;

  bool get isNew => id == null;

  /// Validation used by both the form and the repository.
  String? validate() {
    final n = name.trim();
    if (n.isEmpty) return 'Item name is required.';
    if (n.length > 80) return 'Item name can be at most 80 characters.';
    if (quantity < 1) return 'Quantity must be at least 1.';
    if (purchasePrice != null && purchasePrice! < 0) return 'Price can’t be negative.';
    if (purchaseDate != null && warrantyExpiresOn != null && warrantyExpiresOn!.isBefore(purchaseDate!)) {
      return 'Warranty can’t end before the purchase date.';
    }
    if ((description?.length ?? 0) > 1000) return 'Description is too long (1000 characters max).';
    if ((notes?.length ?? 0) > 2000) return 'Notes are too long (2000 characters max).';
    return null;
  }
}
