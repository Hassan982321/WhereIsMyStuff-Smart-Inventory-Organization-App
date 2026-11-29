/// Built-in categories. IDs are fixed and identical to `supabase/seed.sql`.
class SystemCategory {
  const SystemCategory(this.id, this.name, this.icon, this.color);

  final String id;
  final String name;
  final String icon;
  final int color;
}

abstract final class SystemCategories {
  static const documents = SystemCategory('00000000-0000-4000-8000-0000000000c1', 'Documents', 'description', 0xFF3E6FB0);
  static const electronics = SystemCategory('00000000-0000-4000-8000-0000000000c2', 'Electronics', 'devices', 0xFF6A5ACD);
  static const clothing = SystemCategory('00000000-0000-4000-8000-0000000000c3', 'Clothing', 'checkroom', 0xFFC0587E);
  static const medicine = SystemCategory('00000000-0000-4000-8000-0000000000c4', 'Medicine', 'medication', 0xFFD95C5C);
  static const jewellery = SystemCategory('00000000-0000-4000-8000-0000000000c5', 'Jewellery', 'diamond', 0xFFC9962E);
  static const tools = SystemCategory('00000000-0000-4000-8000-0000000000c6', 'Tools', 'handyman', 0xFF7A6A58);
  static const kitchen = SystemCategory('00000000-0000-4000-8000-0000000000c7', 'Kitchen', 'kitchen', 0xFFD98545);
  static const travel = SystemCategory('00000000-0000-4000-8000-0000000000c8', 'Travel', 'luggage', 0xFF2F8C8C);
  static const household = SystemCategory('00000000-0000-4000-8000-0000000000c9', 'Household', 'chair', 0xFF34865C);
  static const other = SystemCategory('00000000-0000-4000-8000-0000000000ca', 'Other', 'category', 0xFF778078);

  static const all = [
    documents,
    electronics,
    clothing,
    medicine,
    jewellery,
    tools,
    kitchen,
    travel,
    household,
    other,
  ];
}
