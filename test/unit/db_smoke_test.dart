import 'package:flutter_test/flutter_test.dart';
import 'package:where_is_my_stuff/core/database/system_categories.dart';

import '../helpers/test_db.dart';

void main() {
  test('in-memory database opens and seeds built-in categories', () async {
    final db = newTestDb();
    addTearDown(db.close);
    final cats = await db.select(db.categories).get();
    expect(cats.length, SystemCategories.all.length);
  });
}
