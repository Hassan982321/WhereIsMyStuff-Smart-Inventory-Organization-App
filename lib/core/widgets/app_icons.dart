import 'package:flutter/material.dart';

/// Maps stored icon keys (strings in the database) to Material icons.
/// Keep keys stable: they are synced between devices.
abstract final class AppIcons {
  static const Map<String, IconData> registry = {
    // categories
    'description': Icons.description_rounded,
    'devices': Icons.devices_rounded,
    'checkroom': Icons.checkroom_rounded,
    'medication': Icons.medication_rounded,
    'diamond': Icons.diamond_rounded,
    'handyman': Icons.handyman_rounded,
    'kitchen': Icons.kitchen_rounded,
    'luggage': Icons.luggage_rounded,
    'chair': Icons.chair_rounded,
    'category': Icons.category_rounded,
    'sports': Icons.sports_basketball_rounded,
    'toys': Icons.toys_rounded,
    'book': Icons.menu_book_rounded,
    'pets': Icons.pets_rounded,
    'baby': Icons.child_friendly_rounded,
    'garden': Icons.yard_rounded,
    'music': Icons.music_note_rounded,
    'camera': Icons.photo_camera_rounded,
    'car': Icons.directions_car_rounded,
    'gift': Icons.card_giftcard_rounded,
    'cleaning': Icons.cleaning_services_rounded,
    'battery': Icons.battery_charging_full_rounded,
    'cable': Icons.cable_rounded,
    'key': Icons.key_rounded,
    'wallet': Icons.account_balance_wallet_rounded,
    // homes
    'home': Icons.home_rounded,
    'apartment': Icons.apartment_rounded,
    'cottage': Icons.cottage_rounded,
    'business': Icons.business_rounded,
    'warehouse': Icons.warehouse_rounded,
    // rooms
    'room': Icons.meeting_room_rounded,
    'bed': Icons.bed_rounded,
    'living': Icons.weekend_rounded,
    'bath': Icons.bathtub_rounded,
    'garage': Icons.garage_rounded,
    'office': Icons.desk_rounded,
    'dining': Icons.dining_rounded,
    'laundry': Icons.local_laundry_service_rounded,
    'stairs': Icons.stairs_rounded,
    'balcony': Icons.balcony_rounded,
    'child': Icons.child_care_rounded,
    'storage': Icons.inventory_rounded,
    // container kinds
    'cupboard': Icons.door_sliding_rounded,
    'wardrobe': Icons.door_front_door_rounded,
    'drawer': Icons.inbox_rounded,
    'shelf': Icons.shelves,
    'box': Icons.inventory_2_rounded,
    'bag': Icons.shopping_bag_rounded,
    'container': Icons.all_inbox_rounded,
    'other': Icons.widgets_rounded,
  };

  static IconData of(String? key) => registry[key] ?? Icons.category_rounded;

  static const categoryChoices = [
    'description', 'devices', 'checkroom', 'medication', 'diamond', 'handyman', 'kitchen', 'luggage', 'chair',
    'sports', 'toys', 'book', 'pets', 'baby', 'garden', 'music', 'camera', 'car', 'gift', 'cleaning', 'battery',
    'cable', 'key', 'wallet', 'category',
  ];
  static const homeChoices = ['home', 'apartment', 'cottage', 'business', 'warehouse'];
  static const roomChoices = [
    'room', 'bed', 'living', 'kitchen', 'bath', 'garage', 'office', 'dining', 'laundry', 'storage', 'child', 'balcony', 'stairs',
  ];

  static const palette = [
    0xFF174C3C, 0xFF34865C, 0xFF2F8C8C, 0xFF3E6FB0, 0xFF6A5ACD, 0xFFC0587E,
    0xFFD95C5C, 0xFFD98545, 0xFFC9962E, 0xFF7A6A58, 0xFF778078,
  ];
}
