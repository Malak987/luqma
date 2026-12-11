import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../home/data/models/main_category_model.dart';
import '../../../home/domain/entities/home_category.dart';
import '../../domain/entities/menu_category.dart';
import '../../domain/queries/catalog_identifiers.dart';
import '../../domain/repositories/category_snapshot_cache.dart';
import '../models/menu_category_model.dart';

/// Public category snapshots only; never stores cart, favorites or credentials.
class CategorySnapshotCacheImpl implements CategorySnapshotCache {
  CategorySnapshotCacheImpl(this._preferences);
  final SharedPreferences _preferences;
  Future<void> _mainWrite = Future<void>.value();
  static const _mainKey = 'catalog_categories_v1_main';
  static const _menuPrefix = 'catalog_categories_v1_menu_';
  static const _maxSnapshotBytes = 16 * 1024;
  static const _maxMenuSnapshots = 24;
  Future<void> _menuWrite = Future<void>.value();

  List<T>? _read<T>(String key, T Function(Object?) parse) {
    try {
      final raw = _preferences.getString(key);
      if (raw == null || utf8.encode(raw).length > _maxSnapshotBytes) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! List) return null;
      return List<T>.unmodifiable(decoded.map(parse));
    } catch (_) {
      return null; // A damaged cache is a miss, not an empty server result.
    }
  }

  @override
  List<HomeCategory>? readMainCategories() =>
      _read(_mainKey, (value) => MainCategoryModel.fromJson(value).toDomain());

  @override
  Future<void> writeMainCategories(List<HomeCategory> categories) {
    final write = _mainWrite.then((_) => _persistMainCategories(categories));
    // A failed write must not block subsequent snapshots.
    _mainWrite = write.catchError((Object _) {});
    return write;
  }

  Future<void> _persistMainCategories(List<HomeCategory> categories) async {
    final values = categories
        .map((x) => <String, Object?>{
              'id': x.id,
              'nameAr': x.nameAr,
              'nameEn': x.nameEn,
              'iconUrl': x.iconUrl,
              'displayOrder': x.displayOrder,
              'isActive': x.isActive,
            })
        .toList();
    final payload = jsonEncode(values);
    if (utf8.encode(payload).length <= _maxSnapshotBytes) {
      await _preferences.setString(_mainKey, payload);
    }
  }

  @override
  List<MenuCategory>? readMenuCategories(String storeId) {
    if (!isCatalogId(storeId)) return null;
    final items = _read('$_menuPrefix${storeId.toLowerCase()}',
        (value) => MenuCategoryModel.fromJson(value).toDomain());
    if (items == null ||
        items.any((x) => x.storeId.toLowerCase() != storeId.toLowerCase()))
      return null;
    return items;
  }

  @override
  Future<void> writeMenuCategories(
      String storeId, List<MenuCategory> categories) async {
    if (!isCatalogId(storeId) ||
        categories.any((x) => x.storeId.toLowerCase() != storeId.toLowerCase()))
      return;
    final values = categories
        .map((x) => <String, Object?>{
              'id': x.id,
              'storeId': x.storeId,
              'nameAr': x.nameAr,
              'nameEn': x.nameEn,
              'imageUrl': x.imageUrl,
              'displayOrder': x.displayOrder,
              'isActive': x.isActive,
              'itemsCount': x.itemsCount,
            })
        .toList();
    final key = '$_menuPrefix${storeId.toLowerCase()}';
    final payload = jsonEncode(values);
    if (utf8.encode(payload).length > _maxSnapshotBytes) return;
    final write = _menuWrite.then((_) async {
      await _preferences.setString(key, payload);
      final others = _preferences.getKeys()
          .where((other) => other != key && other.startsWith(_menuPrefix))
          .toList();
      final excess = others.length - _maxMenuSnapshots + 1;
      if (excess > 0) {
        for (final entry in others.take(excess)) {
          await _preferences.remove(entry);
        }
      }
    });
    _menuWrite = write.catchError((Object _) {});
    await write;
  }
}
