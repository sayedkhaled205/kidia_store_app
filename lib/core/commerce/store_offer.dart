/// Decorative text positioned on the selected placement's artwork. Coordinates
/// are physical percentages of its frame, independent of the reading direction.
class StoreOfferLayer {
  const StoreOfferLayer._(
    this.text,
    this.textAr,
    this.x,
    this.y,
    this.size,
    this.color,
    this.bold,
    this.role,
  );

  final String text, textAr;
  final int x, y, size, color;
  final bool bold;
  final String role;

  String localized(bool arabic) =>
      (arabic && textAr.isNotEmpty) || text.isEmpty ? textAr : text;

  StoreOfferLayer resolve(bool arabic, Map<String, String> values) {
    final override = arabic ? textAr : text;
    final label = role == 'custom'
        ? localized(arabic)
        : override.isNotEmpty
        ? override
        : (values[role] ?? '');
    return StoreOfferLayer._(label, label, x, y, size, color, bold, role);
  }

  static List<StoreOfferLayer> _parse(Object? raw, {required bool canvas}) {
    if (raw is! List) return const [];
    String label(Object? value) => value is String
        ? String.fromCharCodes(value.runes.take(80)).trim()
        : '';
    final layers = <StoreOfferLayer>[];
    for (final layer in raw.take(12).whereType<Map>()) {
      final text = label(layer['text']);
      final ar = label(layer['text_ar']);
      final role =
          canvas &&
              const {
                'tag',
                'reward',
                'title',
                'description',
              }.contains(layer['role'])
          ? layer['role'] as String
          : 'custom';
      if (text.isEmpty && ar.isEmpty && role == 'custom') continue;
      final x = layer['x'], y = layer['y'], size = layer['size'];
      final color = layer['color'];
      layers.add(
        StoreOfferLayer._(
          text,
          ar,
          x is int ? x.clamp(0, 100) : 50,
          y is int ? y.clamp(0, 100) : 50,
          size is int ? size.clamp(10, 32) : 16,
          color is String && RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(color)
              ? 0xff000000 | int.parse(color.substring(1), radix: 16)
              : 0xffffffff,
          layer['bold'] == true,
          role,
        ),
      );
    }
    return List.unmodifiable(layers);
  }
}

/// A coupon may be presented in multiple placements with separate schedules.
/// Only the current store's cart GET confirms a specific version can be used.
typedef ClaimKey = ({
  String id,
  String code,
  String placement,
  int templateId,
  String revision,
});

ClaimKey? _claimKey(String id, String code, Map display) {
  final placement = display['placement'];
  final templateId = display['template_id'];
  final revision = display['template_revision'];
  if (display['claim_coupon'] != true ||
      !id.startsWith('wc-') ||
      code.isEmpty ||
      code.toLowerCase().startsWith('wmauto-') ||
      placement is! String ||
      !const {'popup', 'product', 'cart'}.contains(placement) ||
      templateId is! int ||
      templateId <= 0 ||
      revision is! String ||
      !RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(revision)) {
    return null;
  }
  return (
    id: id,
    code: code.toLowerCase(),
    placement: placement,
    templateId: templateId,
    revision: revision,
  );
}

Map<ClaimKey, String> claimableOffers(Object? extensions) {
  final result = <ClaimKey, String>{};
  if (extensions case {'woomobile': {'claimable_offers': final List entries}}) {
    for (final row in entries) {
      if (row case {
        'id': final String id,
        'code': final String code,
        'display': final Map display,
        'status': final String status,
      }) {
        final key = _claimKey(id, code.trim(), display);
        final end = _campaignEnd(display);
        if (key != null && (end == null || end.isAfter(DateTime.now()))) {
          result[key] = status;
        }
      }
    }
  }
  return Map.unmodifiable(result);
}

DateTime? _campaignEnd(Map display) {
  final raw = display['campaign_end'];
  if (raw == null || raw == '') return null;
  final end = raw is String && raw.length <= 35 ? DateTime.tryParse(raw) : null;
  return end != null && end.isUtc
      ? end
      : DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
}

/// Optional Woo Store API notices. The store computes eligibility and
/// qualifying amounts. A notice must never alter the cart's prices.
class StoreOffer {
  const StoreOffer._({
    required this.id,
    required this.title,
    required this.titleAr,
    required this.description,
    required this.descriptionAr,
    required this.code,
    required this.status,
    required this.kind,
    required this.current,
    required this.target,
    required this.imageUrl,
    required this.popupImageUrl,
    required this.style,
    required this.accent,
    required this.showCode,
    required this.showApply,
    required this.announcement,
    required this.showCountdown,
    required this.showProgress,
    required this.showSuccess,
    required this.showPopup,
    required this.align,
    required this.position,
    required this.showTitle,
    required this.showDescription,
    required this.layers,
    required this.canvas,
    required this.terms,
    required this.termsAr,
    required this.copy,
    required this.copyAr,
    required this.popupSeconds,
    required this.popupDelay,
    required this.claim,
    required this.campaignEnd,
    required this.visual,
    required this.rewardType,
    required this.rewardValue,
    required this.rewardCurrency,
    required this.endsAt,
    required this.remainingMinor,
    required this.isRule,
  });

  final String id, title, titleAr, description, descriptionAr, code;
  final String status, kind, style;
  final String? imageUrl, popupImageUrl;
  final int? accent;
  final String visual, rewardType, rewardValue, rewardCurrency;
  final DateTime? endsAt;
  final BigInt? remainingMinor;
  final PopupDesign? announcement;
  final bool isRule;
  final bool showCountdown;
  final bool showCode, showApply, showProgress, showSuccess, showPopup;
  final String? align;
  final String position;
  final bool showTitle, showDescription;
  final List<StoreOfferLayer> layers;
  final bool canvas;
  final String terms, termsAr;
  final String? copy, copyAr;
  final int popupDelay, popupSeconds;
  final ClaimKey? claim;
  final DateTime? campaignEnd;

  bool activeAt(DateTime now) => endsAt?.isAfter(now) ?? true;

  /// Piece counts or exact currency minor units, never a floating price.
  final BigInt current, target;

  static List<StoreOffer> fromExtensions(Object? extensions) {
    if (extensions case {'woomobile': {'offers': final List entries}}) {
      return _entries(entries);
    }
    return const [];
  }

  /// Null means the response does not advertise launch support (including
  /// older stores and cart mutations). An explicit empty list is authoritative.
  static List<StoreOffer>? launchFromExtensions(Object? extensions) {
    if (extensions case {'woomobile': {'launch_offers': final List entries}}) {
      return _entries(entries, launch: true);
    }
    return null;
  }

  static List<StoreOffer> _entries(List entries, {bool launch = false}) {
    final result = <StoreOffer>[];
    final ids = <String>{};
    for (final entry in entries.whereType<Map>()) {
      final offer = _parse(entry);
      if (offer == null ||
          (!launch && offer.announcement != null) ||
          (launch &&
              (!offer.showPopup ||
                  offer.status != 'eligible' ||
                  offer.kind != 'none'))) {
        continue;
      }
      if (ids.add(offer.id)) result.add(offer);
    }
    return List.unmodifiable(result);
  }

  // Treat malformed optional marketing metadata as absent. Cart, checkout
  // and product data keep their existing independent validation.
  static StoreOffer? _parse(Map row) {
    String text(String key) =>
        row[key] is String ? (row[key] as String).trim() : '';
    BigInt? units(Object? value) => (value is int || value is String)
        ? BigInt.tryParse(value.toString(), radix: 10)
        : null;

    String? artworkUrl(Object? raw) {
      if (raw is! String) return null;
      final value = raw.trim();
      if (value.isEmpty || RegExp(r'[\x00-\x20\\]').hasMatch(value)) {
        return null;
      }
      final uri = Uri.tryParse(value);
      if (uri == null ||
          uri.scheme != 'https' ||
          uri.host.isEmpty ||
          uri.userInfo.isNotEmpty) {
        return null;
      }
      return uri.toString();
    }

    final id = row['id'] is int ? row['id'].toString() : text('id');
    final status = text('status');
    final kind = text('kind');
    if (id.isEmpty ||
        (text('title').isEmpty && text('title_ar').isEmpty) ||
        !const {'progress', 'eligible', 'applied'}.contains(status) ||
        !const {'amount', 'quantity', 'none'}.contains(kind)) {
      return null;
    }
    final current = units(row['current']);
    final target = units(row['target']);
    if (status == 'progress' &&
        (kind == 'none' ||
            current == null ||
            current.isNegative ||
            target == null ||
            target <= current)) {
      return null;
    }
    final display = row['display'] is Map ? row['display'] as Map : const {};
    final color = display['accent'];
    final isRule = text('source') == 'rule' || id.startsWith('wdr-');
    final rewardValue = text('reward_value');
    final rewardCurrency = text('reward_currency');
    final expiry = text('ends_at');
    final end = expiry.length <= 35 ? DateTime.tryParse(expiry) : null;
    final campaignEnd = _campaignEnd(display);
    final couponEnd = end != null && end.isUtc ? end : null;
    final canvas = display['canvas'] == true;
    final delay = display['popup_delay'], duration = display['popup_seconds'];
    return StoreOffer._(
      id: id,
      title: text('title'),
      titleAr: text('title_ar'),
      description: text('description'),
      descriptionAr: text('description_ar'),
      status: status,
      kind: kind,
      current: current ?? BigInt.zero,
      target: target ?? BigInt.zero,
      code: isRule || text('code').toLowerCase().startsWith('wmauto-')
          ? ''
          : text('code'),
      isRule: isRule,
      visual: text('visual_key'),
      rewardType: text('reward_type'),
      rewardCurrency: RegExp(r'^[A-Z]{3}$').hasMatch(rewardCurrency)
          ? rewardCurrency
          : '',
      rewardValue:
          !isRule &&
              RegExp(r'^\d{1,9}(\.\d{1,6})?$').hasMatch(rewardValue) &&
              double.parse(rewardValue) > 0
          ? rewardValue
          : '',
      remainingMinor: units(row['remaining_minor']),
      endsAt:
          campaignEnd != null &&
              (couponEnd == null || campaignEnd.isBefore(couponEnd))
          ? campaignEnd
          : couponEnd,
      campaignEnd: campaignEnd,
      imageUrl: artworkUrl(display['image_url']),
      popupImageUrl: artworkUrl(display['popup_image_url']),
      style: display['style'] is String ? display['style'] as String : 'card',
      accent: color is String && RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(color)
          ? 0xff000000 | int.parse(color.substring(1), radix: 16)
          : null,
      showCode: display['show_code'] == true,
      showApply: display['show_apply'] == true,
      announcement:
          text('source') == 'announcement' && row['announcement'] is Map
          ? PopupDesign(
              row['announcement'] as Map,
              artworkUrl((row['announcement'] as Map)['url']),
            )
          : null,
      showCountdown: display['show_countdown'] != false,
      showProgress: display['show_progress'] != false,
      showSuccess: display['show_success'] != false,
      showPopup: display['show_popup'] == true,
      align: switch (display['align']) {
        'start' => 'start',
        'end' => 'end',
        'center' => 'center',
        _ => null,
      },
      position: display['position'] == 'top' ? 'top' : 'bottom',
      showTitle: display['show_title'] != false,
      // The connector removes hidden merchant copy before adding conditions.
      showDescription: display['show_description'] != false,
      layers: StoreOfferLayer._parse(display['layers'], canvas: canvas),
      canvas: canvas,
      terms: display['terms'] is String ? display['terms'] as String : '',
      copy: display['description'] is String
          ? display['description'] as String
          : null,
      copyAr: display['description_ar'] is String
          ? display['description_ar'] as String
          : null,
      termsAr: display['terms_ar'] is String
          ? display['terms_ar'] as String
          : '',
      popupDelay: delay is int ? delay.clamp(0, 60) : 0,
      popupSeconds: duration is int ? duration.clamp(0, 300) : 0,
      claim: !isRule && display['show_code'] == true
          ? _claimKey(id, text('code'), display)
          : null,
    );
  }

  static Set<String> automaticCodes(Object? extensions) {
    if (extensions case {'woomobile': {'automatic_codes': final List codes}}) {
      return Set.unmodifiable(
        codes.whereType<String>().map((code) => code.toLowerCase()),
      );
    }
    return const {};
  }
}

/// Only promotional home announcements use these presentation options.
class PopupDesign {
  PopupDesign(Map input, this.url) : _data = Map.unmodifiable(input);
  final Map _data;
  final String? url;
  String _text(String k) =>
      _data[k] is String ? (_data[k] as String).trim() : '';
  int _size(String k, int fallback, int min, int max) =>
      _data[k] is int ? (_data[k] as int).clamp(min, max) : fallback;
  int _color(String key, int fallback) {
    final v = _text(key);
    return RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(v)
        ? 0xff000000 | int.parse(v.substring(1), radix: 16)
        : fallback;
  }

  int get width => _size('mobile_width', 90, 65, 96);
  int get radius => _size('radius', 20, 0, 32);
  int get overlay => _size('overlay', 55, 10, 85);
  int get background => _color('background', 0xffffffff);
  int get ink => _color('ink', 0xff122e29);
  bool get imageOnly => _data['image_only'] == true;
  String get frequency => _text('frequency');
  String get version => _text('version');
  String cta(bool ar) => ar && _text('cta_ar').isNotEmpty
      ? _text('cta_ar')
      : _text('cta').isNotEmpty
      ? _text('cta')
      : _text('cta_ar');
}
