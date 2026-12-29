import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobishop_store_app/features/cart/presentation/controllers/cart_controller.dart';
import 'package:mobishop_store_app/features/cart/presentation/providers/cart_state_providers.dart';
import 'package:mobishop_store_app/core/commerce/store_offer.dart';
import 'package:mobishop_store_app/features/cart/domain/entities/cart.dart';
import 'package:mobishop_store_app/features/cart/presentation/widgets/cart_money.dart';
import 'package:mobishop_store_app/shared/widgets/common/app_network_image.dart';

/// Without a cart this is an announcement. Eligibility, progress and
/// redemption always belong to the current cart on the cart screen.
Future<String?> showStoreOfferPopup(
  BuildContext context, {
  required List<StoreOffer> offers,
  Cart? cart,
}) {
  final launch = cart == null;
  if (launch && offers.isNotEmpty && offers.first.announcement != null) {
    return _showAnnouncement(context, offers.first);
  }
  return showDialog<String>(
    context: context,
    barrierColor: const Color(0x9907131C),
    builder: (dialogContext) => _OfferWindow(
      offers: offers,
      launch: launch,
      builder: (visible) => Dialog(
        key: Key(launch ? 'launch-offer-popup' : 'cart-offer-popup'),
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        backgroundColor: Colors.transparent,
        elevation: 0,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 408),
          child: Stack(
            children: [
              SingleChildScrollView(
                padding: const EdgeInsetsDirectional.only(top: 17, end: 5),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final offer in visible)
                      StoreOffers(
                        key: ValueKey(offer.id),
                        offers: [offer],
                        cart: cart,
                        inPopup: true,
                        onApply: launch
                            ? null
                            : (value) => Navigator.of(dialogContext).pop(value),
                      ),
                  ],
                ),
              ),
              PositionedDirectional(
                top: 0,
                end: 0,
                child: CloseButton(
                  style: IconButton.styleFrom(
                    minimumSize: const Size.square(36),
                    padding: const EdgeInsets.all(7),
                    iconSize: 20,
                    backgroundColor: Theme.of(
                      dialogContext,
                    ).colorScheme.surface,
                    foregroundColor: Theme.of(
                      dialogContext,
                    ).colorScheme.onSurface,
                    elevation: 3,
                    shadowColor: Colors.black26,
                    shape: const CircleBorder(),
                    tapTargetSize: MaterialTapTargetSize.padded,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

Future<String?> _showAnnouncement(
  BuildContext context,
  StoreOffer offer,
) async {
  final design = offer.announcement!;
  final route = ModalRoute.of(context);
  if (design.frequency == 'daily' || design.frequency == 'once') {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = 'wm.announcement.${offer.id}';
      final saved = prefs.getString(key)?.split('|');
      final last =
          saved != null && saved.length == 2 && saved.first == design.version
          ? int.tryParse(saved.last)
          : null;
      final now = DateTime.now().millisecondsSinceEpoch;
      if (last != null &&
          (design.frequency == 'once' || now - last < 86400000)) {
        return null;
      }
      if (!context.mounted ||
          route?.isCurrent == false ||
          !offer.activeAt(DateTime.now()) ||
          WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed ||
          Navigator.of(context, rootNavigator: true).canPop()) {
        return null;
      }
      unawaited(
        prefs
            .setString(key, '${design.version}|$now')
            .catchError((Object _) => false),
      );
    } catch (_) {
      /* Session limits still apply on devices without storage. */
    }
  }
  if (!context.mounted ||
      route?.isCurrent == false ||
      !offer.activeAt(DateTime.now())) {
    return null;
  }
  return showDialog<String>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: design.overlay / 100),
    builder: (ctx) => _OfferWindow(
      offers: [offer],
      launch: true,
      builder: (_) => _AnnouncementCard(offer: offer),
    ),
  );
}

class _AnnouncementCard extends StatelessWidget {
  const _AnnouncementCard({required this.offer});
  final StoreOffer offer;
  @override
  Widget build(BuildContext context) {
    final p = offer.announcement!;
    final ar = Localizations.localeOf(context).languageCode == 'ar';
    String localized(String a, String b) => ar && b.isNotEmpty
        ? b
        : a.isNotEmpty
        ? a
        : b;
    final title = localized(offer.title, offer.titleAr);
    final text = localized(offer.description, offer.descriptionAr);
    final url = offer.popupImageUrl;
    final label = p.cta(ar);
    final color = Color(offer.accent ?? 0xff147361);
    final ink = Color(p.ink);
    final action = p.url != null && label.isNotEmpty;
    Widget fallback() => Padding(
      padding: const EdgeInsets.all(26),
      child: Text(
        title,
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 21, color: ink, fontWeight: FontWeight.bold),
      ),
    );
    Future<void> open() async {
      var ok = false;
      try {
        ok = await launchUrl(
          Uri.parse(p.url!),
          mode: LaunchMode.externalApplication,
        );
      } catch (_) {}
      if (!context.mounted || ModalRoute.of(context)?.isCurrent != true) return;
      if (ok) {
        Navigator.of(context).pop();
      } else {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(
            content: Text(ar ? 'تعذّر فتح الرابط' : 'Could not open link'),
          ),
        );
      }
    }

    final width = (MediaQuery.sizeOf(context).width * p.width / 100).clamp(
      0.0,
      560.0,
    );
    return Dialog(
      key: const Key('launch-offer-popup'),
      insetPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 20),
      backgroundColor: Color(p.background),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(p.radius.toDouble()),
      ),
      constraints: BoxConstraints.tightFor(width: width),
      child: Stack(
        children: [
          SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (url != null)
                  Image.network(
                    url,
                    fit: BoxFit.fitWidth,
                    semanticLabel: p.imageOnly ? title : null,
                    excludeFromSemantics: !p.imageOnly,
                    errorBuilder: (_, _, _) =>
                        p.imageOnly ? fallback() : const SizedBox.shrink(),
                  ),
                if (!p.imageOnly || url == null || action)
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      22,
                      url == null ? 48 : 20,
                      22,
                      24,
                    ),
                    child: Column(
                      children: [
                        if (!p.imageOnly || url == null) ...[
                          Text(
                            title,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: ink,
                              fontSize: 23,
                              fontWeight: FontWeight.w800,
                              height: 1.2,
                            ),
                          ),
                          if (text.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Text(
                              text,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: ink,
                                fontSize: 15,
                                height: 1.5,
                              ),
                            ),
                          ],
                        ],
                        if (action) ...[
                          if (!p.imageOnly || url == null)
                            const SizedBox(height: 18),
                          FilledButton(
                            onPressed: open,
                            style: FilledButton.styleFrom(
                              backgroundColor: color,
                              foregroundColor: color.computeLuminance() > .18
                                  ? Colors.black
                                  : Colors.white,
                              minimumSize: const Size.fromHeight(46),
                            ),
                            child: Text(label, textAlign: TextAlign.center),
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          ),
          PositionedDirectional(
            top: 4,
            end: 4,
            child: CloseButton(
              style: IconButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: Colors.black87,
                elevation: 1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A campaign's delay and duration must not affect neighbouring offers. Only
/// remove the dialog that owns these timers, never an unrelated route.
class _OfferWindow extends StatefulWidget {
  const _OfferWindow({
    required this.offers,
    required this.launch,
    required this.builder,
  });
  final List<StoreOffer> offers;
  final bool launch;
  final Widget Function(List<StoreOffer>) builder;
  @override
  State<_OfferWindow> createState() => _OfferWindowState();
}

class _OfferWindowState extends State<_OfferWindow> {
  final _timers = <Timer>[];
  final _visible = <StoreOffer>[];
  @override
  void initState() {
    super.initState();
    if (!widget.launch || widget.offers.isEmpty) {
      _visible.addAll(widget.offers);
      return;
    }
    final first = widget.offers
        .map((o) => o.popupDelay)
        .reduce((a, b) => a < b ? a : b);
    for (final offer in widget.offers) {
      final wait = offer.popupDelay - first;
      if (wait == 0) {
        _add(offer);
      } else {
        _timers.add(
          Timer(Duration(seconds: wait), () {
            if (mounted &&
                ModalRoute.isCurrentOf(context) == true &&
                offer.activeAt(DateTime.now())) {
              setState(() => _add(offer));
            }
          }),
        );
      }
    }
  }

  void _add(StoreOffer offer) {
    _visible.add(offer);
    Duration? duration = offer.popupSeconds == 0
        ? null
        : Duration(seconds: offer.popupSeconds);
    final left = offer.endsAt?.difference(DateTime.now());
    if (left != null && (duration == null || left < duration)) duration = left;
    if (duration == null) return;
    _timers.add(
      Timer(duration, () {
        if (!mounted) return;
        if (_visible.length > 1) {
          setState(() => _visible.remove(offer));
          return;
        }
        final route = ModalRoute.of(context);
        if (route != null && route.isActive) {
          if (route.isCurrent) {
            route.navigator?.pop();
          } else {
            route.navigator?.removeRoute(route);
          }
        }
      }),
    );
  }

  @override
  void dispose() {
    for (final timer in _timers) {
      timer.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(_visible);
}

/// A product can advertise a public offer. Only a fresh cart may show a
/// customer's progress, confirm a discount, or submit a code.
class StoreOffers extends StatefulWidget {
  const StoreOffers({
    super.key,
    required this.offers,
    this.cart,
    this.onApply,
    this.inPopup = false,
  });

  final List<StoreOffer> offers;
  final Cart? cart;
  final bool inPopup;
  final ValueChanged<String>? onApply;

  @override
  State<StoreOffers> createState() => _StoreOffersState();
}

class _StoreOffersState extends State<StoreOffers> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final ar = Localizations.localeOf(context).languageCode == 'ar';
    final offers = widget.offers
        .where((o) => o.campaignEnd?.isAfter(DateTime.now()) ?? true)
        .where(
          (offer) => widget.cart == null
              ? offer.status == 'eligible'
              : offer.status != 'applied' || offer.showSuccess,
        )
        .toList();
    if (offers.isEmpty) return const SizedBox.shrink();
    // Keep the next goal visible even when another offer is already applied.
    final goal = offers
        .where((o) => o.status == 'progress' && o.showProgress)
        .firstOrNull;
    final visible = [
      offers.first,
      if (goal != null && goal != offers.first) goal,
    ];
    final count = offers.length - visible.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final offer in _expanded ? offers : visible)
          Padding(
            key: ValueKey('store-offer-${offer.id}'),
            padding: EdgeInsets.symmetric(
              vertical: widget.inPopup && offers.length == 1 ? 0 : 4,
            ),
            child: _notice(context, offer, ar),
          ),
        if (count > 0)
          TextButton.icon(
            onPressed: () => setState(() => _expanded = !_expanded),
            icon: Icon(_expanded ? Icons.expand_less : Icons.expand_more),
            label: Text(
              _expanded
                  ? (ar ? 'إخفاء باقي العروض' : 'Show less')
                  : (ar ? 'باقي العروض ($count)' : 'More offers ($count)'),
            ),
          ),
      ],
    );
  }

  Widget _notice(BuildContext context, StoreOffer offer, bool ar) {
    final cart = widget.cart;
    final applied = cart != null && offer.status == 'applied';
    final progress =
        cart != null && offer.status == 'progress' && offer.showProgress;
    final code = cart?.automaticCodes.contains(offer.code.toLowerCase()) == true
        ? ''
        : offer.code;
    final canApply =
        cart != null &&
        offer.status == 'eligible' &&
        offer.showApply &&
        code.isNotEmpty &&
        !cart.coupons.any((c) => c.code.toLowerCase() == code.toLowerCase());
    return _OfferTicket(
      inCart: cart != null,
      offer: offer,
      ar: ar,
      applied: applied,
      popup: widget.inPopup,
      remaining: progress ? _remaining(offer, cart, ar) : null,
      additional:
          progress &&
              offer.kind == 'quantity' &&
              (offer.remainingMinor ?? BigInt.zero) > BigInt.zero
          ? formatCartMoney(
              offer.remainingMinor.toString(),
              cart.totals.currency,
            )
          : null,
      canApply: canApply,
      apply: canApply && widget.onApply != null
          ? () => widget.onApply!(code)
          : null,
      copy: !applied && offer.showCode && code.isNotEmpty
          ? () => _copy(context, code, ar)
          : null,
    );
  }

  String _remaining(StoreOffer offer, Cart cart, bool ar) {
    final remaining = offer.target - offer.current;
    if (offer.kind == 'amount') {
      final money = formatCartMoney(remaining.toString(), cart.totals.currency);
      return ar ? 'باقي $money للاستفادة من العرض' : 'Spend $money more';
    }
    if (!ar) {
      return remaining == BigInt.one
          ? 'Add 1 more item'
          : 'Add $remaining more items';
    }
    if (remaining == BigInt.one) return 'باقي قطعة واحدة';
    if (remaining == BigInt.two) return 'باقي قطعتين';
    return remaining <= BigInt.from(10)
        ? 'باقي $remaining قطع'
        : 'باقي $remaining قطعة';
  }

  Future<void> _copy(BuildContext context, String code, bool ar) async {
    String message;
    try {
      await Clipboard.setData(ClipboardData(text: code));
      message = ar ? 'تم نسخ الكود' : 'Code copied';
    } on PlatformException {
      message = ar ? 'تعذّر نسخ الكود' : 'Could not copy code';
    }
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
  }
}

/// Only the text for a real expiry ticks. The store remains authoritative for
/// eligibility, applied codes and savings, including when device time drifts.
class _OfferTicket extends StatefulWidget {
  const _OfferTicket({
    required this.inCart,
    required this.offer,
    required this.ar,
    required this.applied,
    required this.popup,
    required this.remaining,
    required this.additional,
    required this.canApply,
    required this.apply,
    required this.copy,
  });
  final StoreOffer offer;
  final bool ar, applied, popup, canApply, inCart;
  final String? remaining, additional;
  final VoidCallback? apply, copy;

  @override
  State<_OfferTicket> createState() => _OfferTicketState();
}

class _OfferTicketState extends State<_OfferTicket> {
  StoreOffer get offer => widget.offer;
  String tr(String en, String ar) => widget.ar ? ar : en;
  Timer? _timer;
  Duration? _left;
  static const _window = Duration(hours: 48);
  @override
  void initState() {
    super.initState();
    _watchExpiry();
  }

  @override
  void didUpdateWidget(_OfferTicket old) {
    super.didUpdateWidget(old);
    if (old.offer.endsAt != offer.endsAt ||
        old.offer.showCountdown != offer.showCountdown ||
        old.applied != widget.applied) {
      _watchExpiry();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _watchExpiry() {
    _timer?.cancel();
    final end = offer.endsAt;
    _left = null;
    if (end == null || widget.applied) return;
    final d = end.difference(DateTime.now().toUtc());
    _left = d;
    if (d <= Duration.zero) return;
    // Even without countdown text, expire actions when the offer ends.
    final wait = !offer.showCountdown
        ? d
        : d > _window
        ? d - _window
        : const Duration(seconds: 1);
    _timer = Timer(wait, () {
      if (mounted) setState(_watchExpiry);
    });
  }

  String get _caption => switch (offer.rewardType) {
    'shipping' => tr('Free shipping', 'شحن مجاني'),
    'fixed_product' => tr('Off each item', 'خصم للقطعة'),
    'percent' ||
    'fixed_cart' when offer.rewardValue.isNotEmpty => tr('Discount', 'خصم'),
    'gift' => tr('Gift offer', 'عرض هدية'),
    'bulk' => tr('Volume offer', 'عرض الكمية'),
    'bundle' => tr('Bundle deal', 'عرض المجموعة'),
    _ => tr('Special offer', 'عرض خاص'),
  };
  String get _reward {
    final v = offer.rewardValue;
    if (v.isEmpty) return '';
    if (offer.rewardType == 'percent') return '$v%';
    if (!const {'fixed_product', 'fixed_cart'}.contains(offer.rewardType)) {
      return '';
    }
    final currency = offer.rewardCurrency;
    if (currency.isEmpty) return '';
    return widget.ar && currency == 'EGP' ? '$v ج.م' : '$v $currency';
  }

  IconData get _icon => switch (offer.visual) {
    'shipping' => Icons.local_shipping_outlined,
    'qty' || 'bulk' => Icons.shopping_bag_outlined,
    'pair' || 'set' => Icons.layers_outlined,
    'item' => Icons.checkroom_outlined,
    'category' => Icons.grid_view_rounded,
    'full' => Icons.sell_outlined,
    'flash' => Icons.bolt_rounded,
    'limited' => Icons.timer_outlined,
    'bxgx' || 'bxgy' => Icons.card_giftcard_rounded,
    'code' => Icons.confirmation_number_outlined,
    'amount' => Icons.account_balance_wallet_outlined,
    _ => Icons.percent_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = offer.accent == null
        ? theme.colorScheme.primary
        : Color(offer.accent!);
    // Tint bright merchant colours down just enough for white button labels.
    var ink = accent;
    while (ink.computeLuminance() > .18) {
      ink = Color.lerp(ink, const Color(0xff071e27), .17)!;
    }
    final midnight = offer.style == 'midnight';
    final gift = offer.style == 'gift';
    final compact = offer.style == 'compact';
    final banner = offer.style == 'banner';
    final spotlight = offer.style == 'spotlight';
    final ticket = !(midnight || gift || compact || banner || spotlight);
    const navy = Color(0xff111b34),
        gold = Color(0xffffd586),
        rose = Color(0xffab3151);
    final white = theme.brightness == Brightness.light || gift || spotlight;
    final base = white ? Colors.white : theme.colorScheme.surface;
    final text = midnight
        ? Colors.white
        : white
        ? const Color(0xff142d31)
        : theme.colorScheme.onSurface;
    final sub = midnight
        ? const Color(0xffd8dff2)
        : white
        ? const Color(0xff516565)
        : theme.colorScheme.onSurfaceVariant;
    final bg = midnight
        ? navy
        : gift
        ? const Color(0xfffff1f1)
        : spotlight
        ? const Color(0xfffffaed)
        : banner
        ? Color.alphaBlend(ink.withValues(alpha: .09), base)
        : base;
    final strong = midnight
        ? gold
        : gift
        ? rose
        : white
        ? ink
        : Color.lerp(ink, Colors.white, .65)!;
    final action = midnight
        ? gold
        : gift
        ? rose
        : ink;
    final onAction = midnight ? navy : Colors.white;
    final expired = _left != null && _left! <= Duration.zero;
    final timed =
        expired || (offer.showCountdown && _left != null && _left! <= _window);
    final code = widget.copy != null && !expired;
    final canApply = widget.canApply && !expired;
    final placement = widget.popup
        ? 'popup'
        : widget.inCart
        ? 'cart'
        : 'product';
    final claim =
        code && offer.claim != null && offer.claim!.placement == placement;
    final ar = widget.ar;
    final title = (ar && offer.titleAr.isNotEmpty) || offer.title.isEmpty
        ? offer.titleAr
        : offer.title;
    final desc = ar && offer.descriptionAr.isNotEmpty
        ? offer.descriptionAr
        : offer.description;
    final radius = BorderRadius.circular(compact ? 12 : 18);
    final center = spotlight || gift;
    final alignment = center
        ? CrossAxisAlignment.center
        : CrossAxisAlignment.start;
    final align = center ? TextAlign.center : TextAlign.start;
    // Each placement is independent. A missing popup must never use the banner.
    final imageUrl = widget.applied
        ? null
        : widget.popup
        ? offer.popupImageUrl
        : offer.imageUrl;
    final terms = ar && offer.termsAr.isNotEmpty ? offer.termsAr : offer.terms;
    final canvas = offer.canvas && !widget.applied;
    final authored = ar ? offer.copyAr ?? offer.copy : offer.copy;
    final layerValues = {
      'tag': tr('STORE OFFER', 'عرض المتجر'),
      'reward': _reward.isNotEmpty
          ? tr('$_reward off', 'خصم $_reward')
          : offer.isRule
          ? title
          : _caption,
      'title': title,
      'description':
          authored ??
          (terms.isNotEmpty && desc.endsWith(terms)
              ? desc
                    .substring(0, desc.length - terms.length)
                    .replaceFirst(RegExp(r'[\s·]+$'), '')
              : desc),
    };
    final resolved = canvas
        ? offer.layers.map((l) => l.resolve(ar, layerValues)).toList()
        : const <StoreOfferLayer>[];
    final hasTitleLayer = resolved.any(
      (l) => l.role == 'title' && l.text.isNotEmpty,
    );
    final duplicateRuleTitle =
        offer.isRule &&
        resolved.any(
          (l) => l.role == 'reward' && l.text.trim() == title.trim(),
        );
    final layers = widget.applied
        ? const <StoreOfferLayer>[]
        : canvas
        ? [
            for (var i = 0; i < resolved.length; i++)
              if (resolved[i].text.isNotEmpty &&
                  !(duplicateRuleTitle &&
                      hasTitleLayer &&
                      resolved[i].role == 'title' &&
                      resolved[i].text == title &&
                      (ar ? offer.layers[i].textAr : offer.layers[i].text)
                          .isEmpty))
                resolved[i],
          ]
        : offer.layers;
    final above = offer.position == 'top';
    // Compact, banner and inline tickets normally have only a side icon.
    // Give positioned content a full-width hero instead of using that icon.
    final hero =
        ticket && widget.popup ||
        gift ||
        midnight ||
        spotlight ||
        layers.isNotEmpty ||
        (!offer.showTitle && desc.isEmpty) ||
        above;
    final price = _reward;
    final priceDirection = ar && price.endsWith('ج.م')
        ? TextDirection.rtl
        : TextDirection.ltr;
    final smallStub = price.isEmpty;
    final stub = smallStub ? 60.0 : 80.0;
    final titleStyle = theme.textTheme.titleMedium?.copyWith(
      fontSize: compact
          ? 14
          : widget.popup
          ? 19
          : 16,
      fontWeight: FontWeight.w800,
      color: text,
      height: 1.45,
    );
    final detailStyle = theme.textTheme.bodySmall?.copyWith(
      fontSize: compact ? 12 : 13,
      height: 1.45,
      color: sub,
    );
    final actionStyle = theme.textTheme.labelLarge?.copyWith(
      fontWeight: FontWeight.w700,
      color: strong,
    );
    final artwork = _Art(
      icon: _icon,
      gift: gift || offer.rewardType == 'gift',
      dark: midnight,
      tint: ink,
    );
    Widget badge({bool inverted = false}) {
      final size = widget.popup ? 36.0 : 26.0;
      final color = inverted ? Colors.white : strong;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: center
            ? CrossAxisAlignment.center
            : CrossAxisAlignment.start,
        children: [
          Text(
            _caption,
            style: TextStyle(
              fontSize: price.isEmpty ? 18 : 13,
              fontWeight: FontWeight.w700,
              color: color,
              height: 1.35,
            ),
            textAlign: align,
          ),
          if (price.isNotEmpty)
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                price,
                textDirection: priceDirection,
                style: TextStyle(
                  fontSize: size,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -.8,
                  height: 1.2,
                  color: color,
                ),
              ),
            ),
        ],
      );
    }

    // The server strips hidden merchant copy, then adds generated conditions.
    // Those terms must remain readable even when the description is hidden.
    final hasDetail =
        desc.isNotEmpty && (desc != title || !offer.showDescription);
    final hasCopy = !canvas && (offer.showTitle || hasDetail);
    final copyAlign = switch (offer.align) {
      'start' => TextAlign.start,
      'center' => TextAlign.center,
      'end' => TextAlign.end,
      _ => align,
    };
    Widget description() => Column(
      crossAxisAlignment: offer.align == null
          ? alignment
          : CrossAxisAlignment.stretch,
      children: [
        if (offer.showTitle)
          Text(title, textAlign: copyAlign, style: titleStyle),
        if (hasDetail) ...[
          if (offer.showTitle) const SizedBox(height: 4),
          Text(desc, textAlign: copyAlign, style: detailStyle),
        ],
      ],
    );
    final hasFoot =
        code ||
        canApply ||
        widget.remaining != null ||
        widget.applied ||
        timed ||
        (canvas && terms.isNotEmpty);
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (above && hasCopy)
          Padding(
            padding: EdgeInsets.all(compact ? 10 : 14),
            child: description(),
          ),
        if (canvas)
          _LayeredOffer(
            layers: layers,
            arabic: ar,
            child: AspectRatio(
              aspectRatio: widget.popup ? 1 : 2.5,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: midnight
                        ? const [Color(0xff14213e), Color(0xff283451)]
                        : ticket
                        ? [ink, Color.lerp(ink, navy, .53)!]
                        : [
                            bg,
                            Color.alphaBlend(strong.withValues(alpha: .12), bg),
                          ],
                  ),
                ),
                child: imageUrl == null
                    ? LayoutBuilder(
                        builder: (context, bounds) {
                          final width = bounds.maxWidth;
                          final size = width * (widget.popup ? 0.26 : .25);
                          return Stack(
                            children: [
                              Positioned(
                                key: const Key('offer-canvas-art'),
                                left:
                                    width * (widget.popup ? 0.50 : .835) -
                                    size / 2,
                                top:
                                    bounds.maxHeight *
                                        (widget.popup ? 0.18 : .50) -
                                    size / 2,
                                height: size,
                                width: size,
                                child: artwork,
                              ),
                            ],
                          );
                        },
                      )
                    : LayoutBuilder(
                        builder: (context, bounds) => AppNetworkImage(
                          key: ValueKey(
                            widget.popup
                                ? 'offer-popup-art'
                                : 'offer-banner-art',
                          ),
                          imageUrl: imageUrl,
                          width: bounds.maxWidth,
                          height: bounds.maxHeight,
                          fit: BoxFit.contain,
                          decodeAtDisplaySize: true,
                          retryOnTap: false,
                          errorWidget: const SizedBox.shrink(),
                        ),
                      ),
              ),
            ),
          )
        else if (imageUrl != null)
          _OfferArtwork(
            url: imageUrl,
            popup: widget.popup,
            tint: strong,
            fallback: artwork,
            layers: layers,
            arabic: ar,
          )
        else if (hero)
          _LayeredOffer(
            layers: layers,
            arabic: ar,
            child: Container(
              decoration: BoxDecoration(
                gradient: ticket
                    ? LinearGradient(
                        begin: AlignmentDirectional.topStart,
                        end: AlignmentDirectional.bottomEnd,
                        colors: [ink, Color.lerp(ink, navy, .53)!],
                      )
                    : midnight
                    ? const LinearGradient(
                        colors: [Color(0xff14213e), Color(0xff283451)],
                      )
                    : gift
                    ? const LinearGradient(
                        colors: [Color(0xffffe9e6), Color(0xffffd6da)],
                      )
                    : null,
              ),
              padding: EdgeInsetsDirectional.fromSTEB(
                18,
                widget.popup ? 12 : 8,
                14,
                widget.popup ? 12 : 8,
              ),
              child: center
                  ? Column(
                      children: [
                        SizedBox.square(
                          dimension: widget.popup ? 86 : 64,
                          child: artwork,
                        ),
                        badge(),
                      ],
                    )
                  : Row(
                      children: [
                        Expanded(child: badge(inverted: ticket)),
                        SizedBox.square(
                          dimension: widget.popup ? 94 : 74,
                          child: artwork,
                        ),
                      ],
                    ),
            ),
          ),
        if (!canvas &&
            ((!above && hasCopy) ||
                (!hero && (compact || banner)) ||
                (imageUrl != null &&
                    (price.isNotEmpty || offer.rewardType == 'shipping'))))
          Padding(
            padding: EdgeInsets.all(compact ? 10 : 14),
            child: imageUrl != null
                ? Column(
                    crossAxisAlignment: alignment,
                    spacing: 5,
                    children: [
                      // Keep the benefit readable without interpreting pixels.
                      if (price.isNotEmpty || offer.rewardType == 'shipping')
                        Wrap(
                          spacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          alignment: center
                              ? WrapAlignment.center
                              : WrapAlignment.start,
                          children: [
                            Text(_caption, style: actionStyle),
                            if (price.isNotEmpty)
                              Text(
                                price,
                                textDirection: priceDirection,
                                style: actionStyle?.copyWith(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                          ],
                        ),
                      if (!above && hasCopy) description(),
                    ],
                  )
                : !hero && (compact || banner)
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          color: banner ? ink : ink.withValues(alpha: .10),
                          borderRadius: BorderRadius.circular(11),
                        ),
                        width: compact ? 32 : 44,
                        height: compact ? 32 : 44,
                        alignment: Alignment.center,
                        child: Icon(
                          _icon,
                          color: banner ? Colors.white : strong,
                          size: compact ? 18 : 24,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (price.isNotEmpty && !compact)
                              Text(
                                price,
                                textDirection: priceDirection,
                                style: TextStyle(
                                  fontSize: 21,
                                  color: strong,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            if (hasCopy) description(),
                          ],
                        ),
                      ),
                    ],
                  )
                : description(),
          )
        else if (hasFoot)
          SizedBox(height: compact ? 10 : 14),
        if (hasFoot)
          Padding(
            padding: EdgeInsets.fromLTRB(
              compact ? 10 : 14,
              0,
              compact ? 10 : 14,
              compact ? 10 : 14,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: [
                if (claim) _ClaimTicket(offer: offer, ink: strong, arabic: ar),
                if (canvas && terms.isNotEmpty)
                  Text(terms, textAlign: copyAlign, style: detailStyle),
                if (timed)
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 6,
                    children: [
                      Icon(Icons.schedule_rounded, size: 16, color: strong),
                      Text(
                        expired
                            ? tr('Offer ended', 'انتهى العرض')
                            : tr('Ends in', 'ينتهي خلال'),
                        style: actionStyle,
                      ),
                      if (!expired)
                        Text(
                          [
                            _left!.inHours,
                            _left!.inMinutes % 60,
                            _left!.inSeconds % 60,
                          ].map((v) => v.toString().padLeft(2, '0')).join(':'),
                          textDirection: TextDirection.ltr,
                          style: actionStyle?.copyWith(
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                    ],
                  ),
                if (widget.remaining != null && !expired) ...[
                  Semantics(
                    liveRegion: true,
                    child: Wrap(
                      alignment: center
                          ? WrapAlignment.center
                          : WrapAlignment.start,
                      spacing: 5,
                      children: [
                        Text(
                          widget.remaining!,
                          style: actionStyle,
                          textAlign: align,
                        ),
                        if (widget.additional != null)
                          Text(
                            tr('and ', 'و ') + widget.additional!,
                            style: actionStyle,
                            textAlign: align,
                          ),
                      ],
                    ),
                  ),
                  LinearProgressIndicator(
                    value: offer.current / offer.target,
                    color: midnight
                        ? gold
                        : gift
                        ? rose
                        : ink,
                    backgroundColor: strong.withValues(alpha: .15),
                    minHeight: compact ? 4 : 7,
                    borderRadius: radius,
                    semanticsLabel: title,
                  ),
                ],
                if (widget.applied)
                  Semantics(
                    liveRegion: true,
                    child: Row(
                      mainAxisAlignment: center
                          ? MainAxisAlignment.center
                          : MainAxisAlignment.start,
                      children: [
                        Icon(Icons.verified_rounded, size: 20, color: strong),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            tr('Offer applied', 'تم تطبيق العرض'),
                            style: actionStyle,
                          ),
                        ),
                      ],
                    ),
                  ),
                if (!claim && (code || canApply))
                  LayoutBuilder(
                    builder: (context, bounds) {
                      final copyButton = OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: strong,
                          backgroundColor: strong.withValues(alpha: .06),
                          side: BorderSide(
                            color: strong.withValues(alpha: .48),
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(11),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 9,
                          ),
                          minimumSize: const Size(0, 44),
                        ),
                        onPressed: widget.copy,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Flexible(
                              child: Text(
                                offer.code,
                                textDirection: TextDirection.ltr,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: .8,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Icon(
                              Icons.copy_rounded,
                              size: 16,
                              semanticLabel: tr('Copy code', 'نسخ الكود'),
                            ),
                          ],
                        ),
                      );
                      final apply = FilledButton(
                        key: ValueKey('apply-offer-${offer.id}'),
                        style: FilledButton.styleFrom(
                          foregroundColor: onAction,
                          backgroundColor: action,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(11),
                          ),
                          minimumSize: const Size(0, 44),
                        ),
                        onPressed: widget.apply,
                        child: Text(
                          tr('Apply offer', 'تطبيق العرض'),
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      );
                      if (!code) return apply;
                      if (!canApply) return copyButton;
                      if (bounds.maxWidth < 240 ||
                          offer.code.length > (bounds.maxWidth < 268 ? 7 : 9) ||
                          MediaQuery.textScalerOf(context).scale(14) > 16) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: 4,
                          children: [copyButton, apply],
                        );
                      }
                      return Row(
                        spacing: 8,
                        children: [
                          Expanded(child: copyButton),
                          Expanded(child: apply),
                        ],
                      );
                    },
                  ),
              ],
            ),
          ),
      ],
    );
    final card = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: widget.popup || compact || banner
            ? null
            : [
                BoxShadow(
                  color: const Color(0xff132e36).withValues(alpha: .08),
                  offset: const Offset(0, 3),
                  blurRadius: 10,
                ),
              ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: bg,
            borderRadius: radius,
            border: widget.popup
                ? null
                : Border.all(color: strong.withValues(alpha: .18)),
          ),
          child: !canvas && ticket && !hero && imageUrl == null
              ? Stack(
                  children: [
                    PositionedDirectional(
                      start: 0,
                      top: 0,
                      bottom: 0,
                      width: stub,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [ink, Color.lerp(ink, navy, .50)!],
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 5,
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox.square(
                                dimension: smallStub ? 46 : 54,
                                child: artwork,
                              ),
                              if (price.isNotEmpty)
                                Flexible(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      price,
                                      textDirection: priceDirection,
                                      style: const TextStyle(
                                        fontSize: 19,
                                        color: Colors.white,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    PositionedDirectional(
                      start: stub - 7,
                      width: 12,
                      top: 0,
                      bottom: 0,
                      child: CustomPaint(
                        painter: _TicketSeam(theme.colorScheme.surface),
                      ),
                    ),
                    Padding(
                      padding: EdgeInsetsDirectional.only(start: stub),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: smallStub ? 64 : 107,
                        ),
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: details,
                        ),
                      ),
                    ),
                  ],
                )
              : details,
        ),
      ),
    );
    return offer.showTitle && !canvas
        ? card
        : Semantics(
            label: title,
            container: true,
            explicitChildNodes: true,
            child: card,
          );
  }
}

String couponClaimLabel(CouponClaimState? state, bool ar) => switch (state) {
  CouponClaimState.checking || CouponClaimState.applying =>
    ar ? 'جارٍ التحقق من السلة…' : 'Checking your cart…',
  CouponClaimState.applied => ar ? 'تم تطبيق الكوبون' : 'Coupon applied',
  CouponClaimState.queued =>
    ar
        ? 'محفوظ لهذه الجلسة حتى تستوفي السلة الشروط'
        : 'Saved for this session until your cart qualifies',
  CouponClaimState.failed =>
    ar
        ? 'لم يتأكد تطبيق الكوبون. راجع السلة'
        : 'Coupon not confirmed. Check your cart.',
  null => ar ? 'انسخ وأرسل للسلة' : 'Copy & send to cart',
};

class _ClaimTicket extends ConsumerStatefulWidget {
  const _ClaimTicket({
    required this.offer,
    required this.ink,
    required this.arabic,
  });
  final StoreOffer offer;
  final Color ink;
  final bool arabic;
  @override
  ConsumerState<_ClaimTicket> createState() => _ClaimTicketState();
}

class _ClaimTicketState extends ConsumerState<_ClaimTicket> {
  bool _busy = false;
  bool? _copied;
  bool _failed = false;
  Future<void> _send() async {
    final offer = widget.offer;
    if (_busy || !offer.activeAt(DateTime.now())) return;
    setState(() {
      _busy = true;
      _copied = null;
      _failed = false;
    });
    final controller = ref.read(cartControllerProvider.notifier);
    unawaited(_copyCode(offer));
    final result = await controller.claimCoupon(offer);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _failed = result == CouponClaimState.failed;
    });
  }

  Future<void> _copyCode(StoreOffer offer) async {
    bool copied = false;
    try {
      await Clipboard.setData(ClipboardData(text: offer.code));
      copied = true;
    } on PlatformException {
      // Local clipboard permissions do not change a server result.
    } on MissingPluginException {
      // Some embedded preview platforms have no clipboard.
    }
    if (mounted && widget.offer.code == offer.code) {
      setState(() => _copied = copied);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ar = widget.arabic;
    final ink = widget.ink;
    final code = widget.offer.code;
    CouponClaimState? status;
    bool blocked = false;
    if (ref.exists(cartControllerProvider)) {
      final snapshot = ref.watch(cartControllerProvider);
      final cart = snapshot.asData?.value;
      blocked = cart?.hasPendingMutation == true || cart?.isRefreshing == true;
      status = ref.read(cartControllerProvider.notifier).claimState(code);
    }
    if (_busy) status = CouponClaimState.checking;
    if (status == null && _failed) status = CouponClaimState.failed;
    final enabled =
        !blocked && (status == null || status == CouponClaimState.failed);
    final success = status == CouponClaimState.applied;
    final waiting = status == CouponClaimState.queued;
    final icon = success
        ? Icons.check_circle_outline
        : waiting
        ? Icons.bookmark_added_outlined
        : status == CouponClaimState.failed
        ? Icons.refresh
        : _busy
        ? Icons.shopping_cart_checkout_rounded
        : Icons.copy_rounded;
    return Semantics(
      liveRegion: true,
      child: Material(
        color: ink.withValues(alpha: .07),
        shape: RoundedRectangleBorder(
          side: BorderSide(color: ink.withValues(alpha: .35)),
          borderRadius: BorderRadius.circular(14),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('claim-coupon-${widget.offer.id}'),
          onTap: enabled ? _send : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Icon(Icons.confirmation_number_outlined, color: ink, size: 26),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        code,
                        textDirection: TextDirection.ltr,
                        style: TextStyle(
                          color: ink,
                          fontWeight: FontWeight.w900,
                          fontSize: 18,
                          letterSpacing: 1,
                        ),
                      ),
                      AnimatedSize(
                        duration: const Duration(milliseconds: 200),
                        child: Text(
                          couponClaimLabel(status, ar),
                          style: TextStyle(
                            color: ink,
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      if (_copied != null)
                        Text(
                          _copied == true
                              ? (ar ? 'تم نسخ الكود' : 'Code copied')
                              : (ar ? 'تعذر النسخ' : 'Could not copy'),
                          style: TextStyle(fontSize: 12, color: ink),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 320),
                  transitionBuilder: (child, animation) => ScaleTransition(
                    scale: CurvedAnimation(
                      parent: animation,
                      curve: Curves.easeOutBack,
                    ),
                    child: FadeTransition(opacity: animation, child: child),
                  ),
                  child: Icon(
                    icon,
                    key: ValueKey(status),
                    color: ink,
                    size: 22,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Only the visual area can carry merchant text. Copy, checkout terms and
/// cart actions sit outside this stack and never become covered or untappable.
class _LayeredOffer extends StatelessWidget {
  const _LayeredOffer({
    required this.layers,
    required this.arabic,
    required this.child,
  });
  final List<StoreOfferLayer> layers;
  final bool arabic;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (layers.isEmpty) return child;
    return Stack(
      key: const Key('offer-layer-frame'),
      fit: StackFit.passthrough,
      children: [
        child,
        for (final layer in layers)
          Positioned.fill(
            child: IgnorePointer(
              child: LayoutBuilder(
                builder: (context, area) {
                  if (area.maxWidth <= 12 || area.maxHeight <= 12) {
                    return const SizedBox.shrink();
                  }
                  return CustomSingleChildLayout(
                    delegate: _LayerAnchor(layer.x, layer.y),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: area.maxWidth - 12,
                        ),
                        child: Text(
                          layer.localized(arabic),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: layer.size * area.maxWidth / 360,
                            height: 1.25,
                            color: Color(layer.color),
                            fontWeight: layer.bold
                                ? FontWeight.w700
                                : FontWeight.w400,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
      ],
    );
  }
}

class _LayerAnchor extends SingleChildLayoutDelegate {
  const _LayerAnchor(this.x, this.y);
  final int x, y;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints(
        maxWidth: constraints.maxWidth - 12,
        maxHeight: constraints.maxHeight - 12,
      );

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    double position(int percent, double extent, double child) {
      final center = extent * percent / 100;
      return (center - child / 2).clamp(
        6.0,
        (extent - child - 6).clamp(6.0, extent),
      );
    }

    return Offset(
      position(x, size.width, childSize.width),
      position(y, size.height, childSize.height),
    );
  }

  @override
  bool shouldRelayout(_LayerAnchor oldDelegate) =>
      x != oldDelegate.x || y != oldDelegate.y;
}

/// Without text layers an unavailable image collapses to the built-in mark.
class _OfferArtwork extends StatelessWidget {
  const _OfferArtwork({
    required this.url,
    required this.popup,
    required this.tint,
    required this.fallback,
    required this.layers,
    required this.arabic,
  });

  final String url;
  final bool popup;
  final Color tint;
  final Widget fallback;
  final List<StoreOfferLayer> layers;
  final bool arabic;

  @override
  Widget build(BuildContext context) {
    return Padding(
      // Keep the image corners inside the card's rounded clipping area.
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
      child: LayoutBuilder(
        builder: (context, bounds) {
          final width = bounds.maxWidth;
          final height = width * (popup ? 1 : 480 / 1200);
          final image = ExcludeSemantics(
            child: AppNetworkImage(
              key: ValueKey(popup ? 'offer-popup-art' : 'offer-banner-art'),
              imageUrl: url,
              width: width,
              height: height,
              fit: BoxFit.contain,
              decodeAtDisplaySize: true,
              retryOnTap: false,
              placeholder: Container(
                height: height,
                color: tint.withValues(alpha: .06),
              ),
              errorWidget: Center(
                child: SizedBox.square(dimension: 60, child: fallback),
              ),
            ),
          );
          if (layers.isEmpty) return image;
          return _LayeredOffer(
            layers: layers,
            arabic: arabic,
            child: SizedBox(width: width, height: height, child: image),
          );
        },
      ),
    );
  }
}

class _Art extends StatelessWidget {
  const _Art({
    required this.icon,
    required this.gift,
    required this.dark,
    required this.tint,
  });
  final IconData icon;
  final bool gift, dark;
  final Color tint;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      painter: _Ribbon(gift, dark),
      child: gift
          ? null
          : Center(
              child: Transform.rotate(
                angle: -.20,
                child: FittedBox(
                  child: Padding(
                    padding: const EdgeInsets.all(35),
                    child: Icon(
                      icon,
                      size: 30,
                      color: dark ? const Color(0xff764416) : tint,
                    ),
                  ),
                ),
              ),
            ),
    ),
  );
}

/// Layered paper tag or wrapped parcel. Coordinates use a 100px artboard.
class _Ribbon extends CustomPainter {
  const _Ribbon(this.gift, this.dark);
  final bool gift, dark;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100, size.height / 100);
    final paint = Paint()..isAntiAlias = true;
    void plate(Rect rect, Radius corners, Color a, Color b) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, corners),
        paint
          ..color = Colors.white
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [a, b],
          ).createShader(rect),
      );
      paint.shader = null;
    }

    void sparkle(double x, double y, double r, Color color) {
      final path = Path()
        ..moveTo(x, y - r)
        ..quadraticBezierTo(x + .1 * r, y - .1 * r, x + r, y)
        ..quadraticBezierTo(x + .1 * r, y + .1 * r, x, y + r)
        ..quadraticBezierTo(x - .1 * r, y + .1 * r, x - r, y)
        ..quadraticBezierTo(x - .1 * r, y - .1 * r, x, y - r)
        ..close();
      canvas.drawPath(path, paint..color = color);
    }

    const gold = Color(0xffffcb67),
        lemon = Color(0xffffecae),
        mint = Color(0xffa4edd9);
    canvas.drawCircle(
      const Offset(50, 50),
      43,
      paint..color = Colors.white.withValues(alpha: .12),
    );
    canvas.save();
    canvas.translate(50, 50);
    canvas.rotate(-.2);
    canvas.drawOval(
      const Rect.fromLTWH(-27, 33, 58, 8),
      paint..color = const Color(0x22001623),
    );
    if (gift) {
      const red = Color(0xffac2441), coral = Color(0xffec5c6e);
      final bow = Path()
        ..moveTo(0, -14)
        ..cubicTo(-42, -42, -10, -53, 0, -14)
        ..cubicTo(42, -42, 10, -53, 0, -14);
      canvas.drawPath(
        bow,
        paint
          ..color = red
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6
          ..strokeCap = StrokeCap.round,
      );
      paint.style = PaintingStyle.fill;
      plate(
        const Rect.fromLTWH(-26, -11, 52, 43),
        const Radius.circular(6),
        coral,
        red,
      );
      plate(
        const Rect.fromLTWH(-30, -17, 60, 14),
        const Radius.circular(4),
        const Color(0xffff8891),
        coral,
      );
      plate(
        const Rect.fromLTWH(-5, -17, 10, 49),
        const Radius.circular(1),
        lemon,
        gold,
      );
      canvas.drawCircle(const Offset(0, -17), 6, paint..color = gold);
    } else {
      canvas.save();
      canvas.rotate(.5);
      plate(
        const Rect.fromLTWH(-19, -28, 45, 59),
        const Radius.circular(7),
        dark ? mint : gold,
        dark ? const Color(0xff5184a7) : const Color(0xffef9451),
      );
      canvas.restore();
      plate(
        const Rect.fromLTWH(-24, -31, 46, 62),
        const Radius.circular(8),
        dark ? lemon : Colors.white,
        dark ? gold : const Color(0xffddf5ef),
      );
      canvas.drawCircle(
        const Offset(0, -23),
        3.2,
        paint..color = const Color(0xff315450),
      );
      for (double x = -15; x <= 15; x += 5) {
        canvas.drawLine(
          Offset(x, 18),
          Offset(x + 2, 18),
          paint
            ..color = const Color(0x59003836)
            ..strokeWidth = 1.8,
        );
      }
    }
    canvas.restore();
    sparkle(14, 23, 9, gift ? const Color(0xffdd4563) : gold);
    sparkle(87, 66, 9, dark ? gold : mint);
    sparkle(84, 14, 6, dark ? mint : lemon);
    sparkle(25, 87, 6, gold);
    canvas.drawCircle(const Offset(12, 67), 2, paint..color = gold);
    canvas.drawCircle(const Offset(90, 40), 2.8, paint..color = lemon);
  }

  @override
  bool shouldRepaint(_Ribbon old) => old.gift != gift || old.dark != dark;
}

class _TicketSeam extends CustomPainter {
  const _TicketSeam(this.surface);
  final Color surface;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: .56)
      ..strokeWidth = 1;
    final h = size.height;
    final x = size.width / 2;
    for (double y = 11; y < h - 10; y += 6) {
      canvas.drawLine(Offset(x, y), Offset(x, y + 3), paint);
    }
    canvas.drawCircle(Offset(x, 0), 6, paint..color = surface);
    canvas.drawCircle(Offset(x, h), 6, paint);
  }

  @override
  bool shouldRepaint(_TicketSeam old) => old.surface != surface;
}
