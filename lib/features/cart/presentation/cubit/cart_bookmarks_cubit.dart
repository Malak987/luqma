import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Device-local bookmarks scoped to the signed-in customer and configuration.
class CartBookmarksCubit extends Cubit<Set<String>> {
  CartBookmarksCubit(this._preferences, this._userId) : super(const {});
  final SharedPreferences _preferences;
  final Future<String?> Function() _userId;
  Future<void> _pending = Future<void>.value();
  String? _key;

  Future<void> load() async {
    final user = await _userId();
    if (isClosed || user == null || user.isEmpty) return;
    _key = 'cart_bookmarks_v1_$user';
    emit(Set.unmodifiable(_preferences.getStringList(_key!) ?? <String>[]));
  }

  Future<bool> toggle(String line) {
    final operation = _pending.then((_) async {
      if (_key == null) await load();
      if (isClosed || _key == null) return false;
      final next = {...state};
      if (!next.remove(line)) next.add(line);
      if (!await _preferences.setStringList(_key!, next.toList())) return false;
      if (!isClosed) emit(Set.unmodifiable(next));
      return true;
    }).catchError((Object _) => false);
    _pending = operation.then<void>((_) {});
    return operation;
  }
}
