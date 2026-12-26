import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import '../models/free_number.dart';
import '../services/api_exception.dart';
import '../services/free_number_client.dart';
import '../services/storage_service.dart';

class FreeNumberState {
  /// The numbers the user took, newest first.
  final List<FreeNumber> numbers;

  /// Whether a new number is being looked for.
  final bool isSearching;
  final String? error;

  const FreeNumberState({
    this.numbers = const [],
    this.isSearching = false,
    this.error,
  });
}

/// The messages that arrived between two states, with their numbers.
List<(FreeNumber, FreeSms)> newFreeSms(
  FreeNumberState? previous,
  FreeNumberState next,
) {
  final known = {
    for (final number in previous?.numbers ?? const <FreeNumber>[])
      number.fullNumber: number.messages.firstOrNull?.id ?? 0,
  };
  return [
    for (final number in next.numbers)
      // A number that was not there before was taken or restored just now.
      if (known[number.fullNumber] case final last?)
        for (final sms in number.messages)
          if (sms.id > last) (number, sms),
  ];
}

/// Takes free public numbers and collects the messages they receive.
class FreeNumberNotifier extends StateNotifier<FreeNumberState> {
  final FreeNumberClient _client;
  final Random _random;

  Timer? _timer;
  bool _inForeground = true;
  bool _isChecking = false;
  late final Future<void> _restored = _restore();

  FreeNumberNotifier(this._client, {Random? random})
      : _random = random ?? Random.secure(),
        super(const FreeNumberState());

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _restore() async {
    try {
      final numbers = await StorageService.getFreeNumbers();
      if (mounted && numbers.isNotEmpty) _show(numbers);
    } catch (_) {
      // The user takes a new number.
    }
    try {
      await StorageService.deletePaidNumberData();
    } catch (_) {
      // Tried again at the next start.
    }
  }

  void _show(List<FreeNumber> numbers, {String? error}) => state =
      FreeNumberState(
        numbers: numbers,
        isSearching: state.isSearching,
        error: error ?? state.error,
      );

  Future<void> _save() async {
    try {
      await StorageService.storeFreeNumbers(state.numbers);
    } catch (_) {
      // The numbers still work until the app closes.
    }
  }

  /// Takes a random number. Returns it, or null after a failure.
  Future<FreeNumber?> take() async {
    if (state.isSearching) return null;
    state = FreeNumberState(numbers: state.numbers, isSearching: true);
    await _restored;
    FreeNumber? found;
    String? error;
    try {
      found = await _find();
      if (found == null) error = 'No free number is available right now.';
    } catch (e) {
      error = describeError(e);
    }
    if (!mounted) return null;
    state = FreeNumberState(
      numbers: [
        if (found != null) found,
        ...state.numbers,
      ].take(AppConfig.maxFreeNumbers).toList(),
      error: error,
    );
    if (found != null) await _save();
    _schedule();
    return found;
  }

  /// Picks a random number that still receives messages, if there is one.
  Future<FreeNumber?> _find() async {
    final known = {for (final number in state.numbers) number.fullNumber};
    final countries = [...(await _client.getListing()).countries]
      ..shuffle(_random);
    FreeNumber? quiet;
    for (final country in countries.take(AppConfig.freeNumberAttempts)) {
      var listing = await _client.getListing(country: country);
      final choices = [
        for (final MapEntry(:key, :value) in listing.numbers.entries)
          if (!known.contains('+$value')) key,
      ];
      if (listing.country != country || choices.isEmpty) continue;
      final number = choices[_random.nextInt(choices.length)];
      if (number != listing.number) {
        listing = await _client.getListing(country: country, number: number);
        if (listing.number != number) continue;
      }
      final newest = listing.messages.firstOrNull;
      final taken = FreeNumber(
        country: country,
        number: number,
        fullNumber: '+${listing.numbers[number]}',
        sinceId: [0, for (final sms in listing.messages) sms.id].reduce(max),
        takenAt: DateTime.now(),
      );
      final active = newest?.createdAt?.isAfter(
            DateTime.now().subtract(AppConfig.freeNumberFreshness),
          ) ??
          false;
      if (active) return taken;
      quiet ??= taken;
    }
    return quiet;
  }

  /// Loads new messages of all numbers.
  Future<void> refresh() async {
    await _restored;
    if (!mounted) return;
    state = FreeNumberState(
      numbers: state.numbers,
      isSearching: state.isSearching,
    );
    final error = await _check();
    if (error != null && mounted) _show(state.numbers, error: error);
    _schedule();
  }

  Future<String?> _check() async {
    if (_isChecking) return null;
    _isChecking = true;
    try {
      for (final number in [...state.numbers]) {
        if (number.isGone) continue;
        final listing = await _client.getListing(
          country: number.country,
          number: number.number,
        );
        if (!mounted) return null;
        final isGone = listing.number != number.number ||
            listing.country != number.country;
        final newest = number.messages.firstOrNull?.id ?? number.sinceId;
        // The service lists only the latest messages, so those that are
        // already here are kept.
        final updated = number.copyWith(
          isGone: isGone,
          messages: [
            if (!isGone)
              for (final sms in listing.messages)
                if (sms.id > newest) sms,
            ...number.messages,
          ].take(AppConfig.maxFreeSms).toList(),
        );
        // The list may have changed in the meantime.
        _show([
          for (final other in state.numbers)
            other.fullNumber == number.fullNumber ? updated : other,
        ]);
        if (updated.messages.firstOrNull?.id != number.messages.firstOrNull?.id) {
          await _save();
        }
        if (!mounted) return null;
      }
      return null;
    } catch (e) {
      return describeError(e);
    } finally {
      _isChecking = false;
    }
  }

  /// Checks for a while after a number was taken. Later, the user refreshes.
  void _schedule() {
    _timer?.cancel();
    if (!mounted || !_inForeground) return;
    final limit = DateTime.now().subtract(AppConfig.freeNumberPollingTime);
    final isWaiting = state.numbers
        .any((number) => !number.isGone && number.takenAt.isAfter(limit));
    if (!isWaiting) return;
    _timer = Timer(AppConfig.freeNumberPollingInterval, () async {
      // A failure is not shown; the next check tries again.
      await _check();
      _schedule();
    });
  }

  void setForeground(bool inForeground) {
    if (_inForeground == inForeground) return;
    _inForeground = inForeground;
    if (!inForeground) {
      _timer?.cancel();
    } else if (state.numbers.isNotEmpty) {
      _check().then((_) => _schedule());
    }
  }

  Future<void> remove(FreeNumber number) async {
    _show([
      for (final other in state.numbers)
        if (other.fullNumber != number.fullNumber) other,
    ]);
    await _save();
    _schedule();
  }

  void clearError() => state = FreeNumberState(
        numbers: state.numbers,
        isSearching: state.isSearching,
      );
}

final phoneHttpClientProvider = Provider<http.Client>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return client;
});

final freeNumberProvider =
    StateNotifierProvider<FreeNumberNotifier, FreeNumberState>((ref) {
  final notifier = FreeNumberNotifier(
    FreeNumberClient(ref.watch(phoneHttpClientProvider)),
  );
  Future.microtask(notifier.refresh);
  return notifier;
});
