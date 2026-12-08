import 'dart:convert';

import '../../../../core/error/failures.dart';

enum VerificationOperation { passwordReset, emailVerification }

typedef VerificationLimit = ({int seconds, int remaining, bool locked});

/// Stores only normalized identifiers and counters through encrypted storage.
/// Requests reserve an attempt before sending so an ambiguous failure, restart
/// or concurrent screen cannot reuse an attempt that may have reached the API.
class VerificationResendLimiter {
  VerificationResendLimiter({
    required Future<String?> Function() read,
    required Future<void> Function(String) write,
    DateTime Function()? clock,
  })  : _write = write,
        _wallStart = (clock ?? DateTime.now)(),
        _clock = clock {
    _loaded = _load(read);
  }

  static const schedule = [
    Duration(minutes: 1),
    Duration(minutes: 2),
    Duration(minutes: 10),
    Duration(minutes: 20),
    Duration(hours: 1),
  ];

  final Future<void> Function(String) _write;
  final DateTime _wallStart;
  final DateTime Function()? _clock;
  final Stopwatch _elapsed = Stopwatch()..start();
  final _flows = <String, ({int count, int next, int savedAt})>{};
  final _inFlight = <String>{};
  late final Future<void> _loaded;
  Future<void> _writes = Future.value();
  bool _ready = false;

  Future<void> get ready => _loaded;
  int get _now => (_clock?.call() ?? _wallStart.add(_elapsed.elapsed))
      .millisecondsSinceEpoch;

  String _key(VerificationOperation operation, String account) =>
      '${operation.name}:${account.trim().toLowerCase()}';

  Future<void> _load(Future<String?> Function() read) async {
    try {
      final raw = await read();
      if (raw != null) {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        for (final entry in decoded.entries) {
          final value = entry.value as List<dynamic>;
          final count = value[0] as int;
          final next = value[1] as int;
          final savedAt = value[2] as int;
          if (count < 0 || count > schedule.length || next < savedAt) continue;
          // Moving the wall clock backwards between launches must not expire
          // a cooldown. Reapply at least the saved remaining duration.
          final now = _now;
          _flows[entry.key] = (
            count: count,
            next: now < savedAt ? now + next - savedAt : next,
            savedAt: now < savedAt ? now : savedAt,
          );
        }
      }
      _ready = true;
    } catch (_) {
      // Fail closed if the attempt ledger cannot be read.
    }
  }

  VerificationLimit status(VerificationOperation operation, String account) {
    final flow = _flows[_key(operation, account)];
    final count = flow?.count ?? 0;
    final remaining = (flow?.next ?? 0) - _now;
    return (
      seconds: remaining > 0 ? (remaining / 1000).ceil() : 0,
      remaining: schedule.length - count,
      locked: !_ready || (count == schedule.length && remaining <= 0),
    );
  }

  Future<void> _persist() {
    final snapshot = jsonEncode(_flows.map(
        (key, flow) => MapEntry(key, [flow.count, flow.next, flow.savedAt])));
    final task = _writes.then((_) => _write(snapshot));
    _writes =
        task.then<void>((_) {}, onError: (Object error, StackTrace stack) {});
    return task;
  }

  Future<void> begin(VerificationOperation operation, String account) async {
    await _loaded;
    if (!_ready || account.trim().isEmpty) return;
    final key = _key(operation, account);
    if (_flows.containsKey(key)) return;
    final now = _now;
    _flows[key] =
        (count: 0, next: now + schedule.first.inMilliseconds, savedAt: now);
    try {
      await _persist();
    } catch (_) {
      _ready = false;
    }
  }

  Future<T?> send<T>(VerificationOperation operation, String account,
      Future<T> Function() request) async {
    await _loaded;
    final key = _key(operation, account);
    final limit = status(operation, account);
    if (!_ready ||
        account.trim().isEmpty ||
        limit.locked ||
        limit.seconds > 0 ||
        !_inFlight.add(key)) return null;
    final previous = _flows[key];
    final count = previous == null ? 0 : previous.count + 1;
    final now = _now;
    // The initial request starts the wait for resend 1. Each resend starts
    // the wait for the next attempt, with a permanent per-flow lock after 5.
    final delay =
        schedule[count < schedule.length ? count : schedule.length - 1];
    _flows[key] =
        (count: count, next: now + delay.inMilliseconds, savedAt: now);
    try {
      try {
        await _persist();
      } catch (_) {
        _ready = false;
        throw const FailureException(Failure(FailureCode.unknown));
      }
      return await request();
    } on FailureException catch (error) {
      final retryAfter = error.failure.retryAfter;
      final flow = _flows[key];
      if (retryAfter != null && flow != null) {
        final now = _now;
        final until = now + retryAfter.inMilliseconds;
        if (until > flow.next) {
          _flows[key] = (count: flow.count, next: until, savedAt: now);
          try {
            await _persist();
          } catch (_) {
            _ready = false;
          }
        }
      }
      rethrow;
    } finally {
      _inFlight.remove(key);
    }
  }

  Future<void> complete(VerificationOperation operation, String account) async {
    await _loaded;
    if (!_ready) return;
    if (_flows.remove(_key(operation, account)) == null) return;
    try {
      await _persist();
    } catch (_) {
      _ready = false;
    }
  }
}
