import 'dart:async';

abstract interface class WishlistRepository {
  Future<List<int>> loadProductIds();

  Future<void> saveProductIds(List<int> productIds);
}

abstract interface class AtomicWishlistRepository
    implements WishlistRepository {
  Future<List<int>> updateAtomically(
    FutureOr<List<int>> Function(List<int> current) update,
  );
}

abstract interface class GuestWishlistImporter {
  Future<int> pendingDeviceItemCount();
  Future<void> importDeviceItems();
}

// Product screens and the wishlist can be mounted together. Serialize their
// read/modify/write operations so a stale screen cannot erase a newer save.
final _wishlistWrites = Expando<Future<void>>();
final _wishlistChanges = Expando<StreamController<List<int>>>();
final _wishlistPreviews = Expando<_WishlistPreview>();
final _otherWishlistReader = Object();

/// In-memory state for the current repository (store/account). Pending intent
/// is visual only. Storage and confirmed change events remain authoritative.
class WishlistMembership {
  const WishlistMembership._(this.confirmed, this.pending, [this.reader]);

  final List<int>? confirmed;
  final Map<int, bool> pending;
  // Non-null only when a confirmed lookup changed the shared presentation.
  final Object? reader;

  bool? contains(int productId) =>
      pending[productId] ?? confirmed?.contains(productId);

  List<int> visibleIds(List<int> fallback) {
    final ids = List<int>.of(confirmed ?? fallback);
    for (final entry in pending.entries) {
      if (entry.value) {
        if (!ids.contains(entry.key)) ids.insert(0, entry.key);
      } else {
        ids.remove(entry.key);
      }
    }
    return List<int>.unmodifiable(ids);
  }
}

class _WishlistIntent {
  _WishlistIntent(this.productId, this.saved);
  final int productId;
  final bool saved;
}

class _WishlistPreview {
  final events = StreamController<WishlistMembership>.broadcast();
  final intents = <_WishlistIntent>[];
  List<int>? confirmed;
  int revision = 0;

  WishlistMembership membership = const WishlistMembership._(null, {});

  void publish({Object? reader}) {
    membership = WishlistMembership._(
      confirmed,
      Map<int, bool>.unmodifiable({
        for (final intent in intents) intent.productId: intent.saved,
      }),
      reader,
    );
    events.add(membership);
  }

  void finish(List<int>? ids, _WishlistIntent? intent, {Object? reader}) {
    if (ids != null) {
      confirmed = List<int>.unmodifiable(ids.where((id) => id > 0).toSet());
      revision++;
    }
    if (intent != null) intents.remove(intent);
    if (ids != null || intent != null) publish(reader: reader);
  }
}

extension WishlistMutation on WishlistRepository {
  _WishlistPreview get _preview =>
      _wishlistPreviews[this] ??= _WishlistPreview();

  WishlistMembership get wishlistMembership => _preview.membership;

  Stream<WishlistMembership> get wishlistMembershipChanges =>
      _preview.events.stream;

  /// Refresh through the real repository while preventing an older read from
  /// replacing a membership already confirmed by a newer read or write.
  Future<List<int>> loadProductIdsForDisplay({Object? reader}) async {
    final preview = _preview;
    final revision = preview.revision;
    final ids = await loadProductIds();
    if (revision == preview.revision) {
      preview.finish(ids, null, reader: reader ?? _otherWishlistReader);
    }
    return preview.confirmed ?? ids;
  }

  Stream<List<int>> get productIdChanges =>
      (_wishlistChanges[this] ??= StreamController<List<int>>.broadcast())
          .stream;

  Future<List<int>> updateProductIds(
    FutureOr<List<int>> Function(List<int> current) update, {
    ({int productId, bool saved})? optimistic,
  }) {
    final result = Completer<List<int>>();
    final preview = _preview;
    final intent = optimistic != null && optimistic.productId > 0
        ? _WishlistIntent(optimistic.productId, optimistic.saved)
        : null;
    if (intent != null) {
      preview.intents.add(intent);
      preview.publish();
    }
    _wishlistWrites[this] = (_wishlistWrites[this] ?? Future<void>.value())
        .then((_) async {
          try {
            if (this is AtomicWishlistRepository) {
              final next = await (this as AtomicWishlistRepository)
                  .updateAtomically(update);
              preview.finish(next, intent);
              _wishlistChanges[this]?.add(List<int>.unmodifiable(next));
              result.complete(next);
              return;
            }
            final current = await loadProductIds();
            final next = (await update(
              List<int>.of(current),
            )).where((id) => id > 0).toSet().toList(growable: false);
            final changed = current.length != next.length ||
                Iterable<int>.generate(
                  current.length,
                ).any((i) => current[i] != next[i]);
            if (changed) {
              await saveProductIds(next);
              _wishlistChanges[this]?.add(List<int>.unmodifiable(next));
            }
            preview.finish(
              next,
              intent,
              reader: changed ? null : _otherWishlistReader,
            );
            result.complete(next);
          } catch (error, stack) {
            preview.finish(null, intent);
            result.completeError(error, stack);
          }
        });
    return result.future;
  }
}

class WishlistStorageException implements Exception {
  const WishlistStorageException(this.message, {this.cause});

  final String message;
  final Object? cause;

  @override
  String toString() => message;
}
