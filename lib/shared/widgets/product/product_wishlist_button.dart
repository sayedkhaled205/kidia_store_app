import 'package:mobishop_store_app/features/wishlist/application/wishlist_access_provider.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mobishop_store_app/features/wishlist/application/wishlist_repository_provider.dart';
import 'package:mobishop_store_app/features/wishlist/domain/repositories/wishlist_repository.dart';
import 'package:mobishop_store_app/shared/widgets/product/product_wishlist_appearance.dart';

class ProductWishlistButton extends ConsumerStatefulWidget {
  const ProductWishlistButton({
    required this.productId,
    required this.appearance,
    this.label,
    super.key,
  });

  final int productId;
  final ProductWishlistAppearance appearance;
  final String? label;

  @override
  ConsumerState<ProductWishlistButton> createState() =>
      _ProductWishlistButtonState();
}

class _ProductWishlistButtonState extends ConsumerState<ProductWishlistButton> {
  late WishlistRepository _repository;
  bool _busy = false;
  StreamSubscription<WishlistMembership>? _changes;
  int _binding = 0;

  bool get _selected =>
      _repository.wishlistMembership.contains(widget.productId) ?? false;

  bool get _pending =>
      _repository.wishlistMembership.pending.containsKey(widget.productId);

  @override
  void initState() {
    super.initState();
    _bind(ref.read(wishlistRepositoryProvider));
    ref.listenManual(wishlistRepositoryProvider, (_, next) {
      if (identical(next, _repository)) return;
      setState(() => _bind(next));
    });
  }

  void _bind(WishlistRepository repository) {
    _changes?.cancel();
    _repository = repository;
    final binding = ++_binding;
    _busy = false;
    _changes = repository.wishlistMembershipChanges.listen((_) {
      if (!mounted || binding != _binding) return;
      setState(() {});
    });
    unawaited(_load(repository));
  }

  @override
  void didUpdateWidget(covariant ProductWishlistButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.productId != widget.productId) _bind(_repository);
  }

  @override
  void dispose() {
    _changes?.cancel();
    super.dispose();
  }

  Future<void> _load(WishlistRepository repository) async {
    try {
      await repository.loadProductIdsForDisplay();
    } catch (_) {
      // Let the user retry with the visible intent after a failed lookup.
    }
  }

  Future<void> _toggle() async {
    if (_busy || _pending) return;
    final access = ref.read(wishlistAccessProvider);
    if (access.loading) return;
    var addAfterSignIn = false;
    if (access.requiresSignIn && !access.signedIn) {
      final productId = widget.productId;
      final signedIn = await context.push<bool>('/auth');
      if (!mounted || signedIn != true || widget.productId != productId) return;
      final current = ref.read(wishlistAccessProvider);
      if (current.loading || !current.signedIn) return;
      final repository = ref.read(wishlistRepositoryProvider);
      if (!identical(repository, _repository)) _bind(repository);
      addAfterSignIn = true;
    }
    if (_busy || _pending) return;
    final binding = _binding;
    final repository = _repository;
    // Preserve the visible intent even when the first read failed or was stale.
    final shouldAdd = addAfterSignIn || !_selected;
    setState(() => _busy = true);
    try {
      final id = widget.productId;
      await repository.updateProductIds(
        (current) => shouldAdd
            ? (current.contains(id) ? current : [id, ...current])
            : current.where((value) => value != id).toList(),
        optimistic: (productId: id, saved: shouldAdd),
      );
    } catch (_) {
      if (mounted && binding == _binding) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              Localizations.localeOf(context).languageCode == 'ar'
                  ? 'تعذر حفظ المفضلة. حاول مرة أخرى.'
                  : 'Unable to save your wishlist. Please try again.',
            ),
          ),
        );
      }
    } finally {
      if (mounted && binding == _binding) setState(() => _busy = false);
    }
  }

  IconData get _icon {
    final bool filled = _selected || widget.appearance.iconStyle == 'filled';
    if (widget.appearance.iconVariant == 'bookmark') {
      return filled ? Icons.bookmark : Icons.bookmark_border;
    }
    return filled ? Icons.favorite_rounded : Icons.favorite_border_rounded;
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.appearance.enabled || widget.productId <= 0) {
      return const SizedBox.shrink();
    }
    final authLoading = ref.watch(wishlistAccessProvider).loading;
    final double shell = widget.appearance.backgroundSize
        .clamp(20, 64)
        .toDouble();
    final button = SizedBox.square(
      dimension: shell,
      child: Material(
        color: widget.appearance.showBackground
            ? widget.appearance.backgroundColor ??
                  Theme.of(context).colorScheme.surface
            : Colors.transparent,
        borderRadius: BorderRadius.circular(
          widget.appearance.backgroundRadius.clamp(0, 40).toDouble(),
        ),
        clipBehavior: Clip.antiAlias,
        child: IconButton(
          key: Key('product-card-wishlist-${widget.productId}'),
          tooltip: widget.label,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(),
          onPressed: _busy || _pending || authLoading ? null : _toggle,
          icon: Icon(
            _icon,
            size: widget.appearance.iconSize.clamp(10, 36).toDouble(),
            color: _selected
                ? Theme.of(context).colorScheme.error
                : widget.appearance.iconColor,
          ),
        ),
      ),
    );
    if (widget.label == null) return button;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        button,
        Text(
          widget.label!,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.labelMedium,
        ),
      ],
    );
  }
}
