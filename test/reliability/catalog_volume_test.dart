import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/features/catalog/data/models/menu_item_page_model.dart';
import 'package:luqma_app/features/catalog/data/models/store_page_model.dart';

String _id(int value) =>
    '00000000-0000-4000-8000-${value.toString().padLeft(12, '0')}';

Map<String, Object?> _store(int value, {bool malformed = false}) =>
    <String, Object?>{
      'id': malformed ? 'not-an-id' : _id(value),
      'nameAr': 'مطعم ${'طويل جداً ' * 20}$value',
      'nameEn': 'Restaurant ${'with a very long English name ' * 12}$value',
      'mainCategoryId': _id(1),
      'isActive': true,
      'descriptionAr': 'وصف ${'مفصل ' * 40}',
      'descriptionEn': 'Description ${'detailed ' * 40}',
      'iconUrl': value.isEven ? null : 'https://cdn.example.test/$value.png',
    };

Map<String, Object?> _envelope(List<Object?> items, {int? count}) =>
    <String, Object?>{
      'message': 'ok',
      'isSucceeded': true,
      'timestamp': '2026-12-10T00:00:00Z',
      'data': <String, Object?>{
        'items': items,
        'pageNumber': 1,
        'totalPages': 1,
        'totalCount': count ?? items.length,
        'hasNextPage': false,
        'hasPreviousPage': false,
      },
    };

void main() {
  test('store pages of 100, 500, 1000, and 10000 parse without dropping valid rows',
      () {
    for (final size in <int>[100, 500, 1000, 10000]) {
      final started = DateTime.now();
      final page = StorePageModel.fromJson(_envelope(<Object?>[
        for (var i = 0; i < size; i++) _store(i + 2),
        _store(1, malformed: true),
        'not-an-object',
      ], count: size));
      final elapsed = DateTime.now().difference(started);
      expect(page.items, hasLength(size), reason: '$size stores');
      expect(page.items.first.nameAr, contains('مطعم'));
      expect(page.items.last.nameEn.length, greaterThan(100));
      expect(elapsed, lessThan(const Duration(seconds: 20)), reason: '$size took $elapsed');
    }
  });

  test('a large menu keeps prices from the response and skips a bad image field', () {
    final page = MenuItemPageModel.fromJson(_envelope(<Object?>[
      for (var i = 0; i < 1000; i++)
        <String, Object?>{
          'id': _id(i + 2),
          'menuCategoryId': _id(1),
          'nameAr': 'طبق $i',
          'nameEn': 'Dish $i',
          'price': 25 + (i % 7),
          'isSoldByWeight': false,
          'isActive': i != 3,
          'imageUrl': i == 4 ? 12 : null,
          'addons': <Object?>[
            for (var addon = 0; addon < 8; addon++)
              <String, Object?>{
                'id': _id(2000 + addon),
                'nameAr': 'إضافة',
                'nameEn': 'Addon',
                'price': addon,
              },
          ],
        },
    ]));
    expect(page.items, hasLength(999));
    expect(page.items.first.price, 25);
    expect(page.items.any((item) => !item.isActive), isTrue);
  });

  test('malformed catalog envelopes fail closed', () {
    expect(() => StorePageModel.fromJson('[]'), throwsFormatException);
    expect(() => StorePageModel.fromJson(<String, Object?>{
      'message': 'ok',
      'isSucceeded': true,
      'timestamp': '2026-12-10T00:00:00Z',
      'data': 'nope',
    }), throwsFormatException);
    expect(() => MenuItemPageModel.fromJson(null), throwsFormatException);
  });
}
