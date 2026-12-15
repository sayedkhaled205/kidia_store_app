import 'package:flutter/material.dart';
import 'package:mobishop_store_app/features/home/domain/entities/home_block.dart';
import 'package:mobishop_store_app/shared/widgets/product/product_quick_add_appearance.dart';
import 'package:mobishop_store_app/shared/widgets/product/product_wishlist_appearance.dart';

abstract final class HomeBlockModel {
  const HomeBlockModel._();

  static HomeBlock fromJson(Map<String, dynamic> json, {String? locale}) {
    final String id = _requiredString(json, 'id');
    final String rawType = _requiredString(json, 'type');
    final HomeBlockType? type = HomeBlockType.tryParse(rawType);
    final bool enabled = _optionalBool(json, 'enabled', fallback: true);
    final Map<String, dynamic> data = _localizedHeadings(_requiredMap(json, 'data'), locale);

    if (type == null) {
      throw FormatException('Unsupported home block type: $rawType');
    }

    return switch (type) {
      HomeBlockType.appHeader => _parseAppHeader(
        id: id,
        enabled: enabled,
        data: data,
      ),
      HomeBlockType.heroSlider => _parseHeroSlider(
        id: id,
        enabled: enabled,
        data: data,
      ),
      HomeBlockType.categoryGrid => _parseCategoryGrid(
        id: id,
        enabled: enabled,
        data: data,
      ),
      HomeBlockType.imageBanner => _parseImageBanner(
        id: id,
        enabled: enabled,
        data: data,
      ),
      HomeBlockType.productCarousel => _parseProductCarousel(
        id: id,
        enabled: enabled,
        data: data,
      ),
      HomeBlockType.productGrid => _parseProductGrid(
        id: id,
        enabled: enabled,
        data: data,
      ),
      HomeBlockType.bundleCollection => _parseBundleCollection(
        id: id,
        enabled: enabled,
        data: data,
      ),
      HomeBlockType.sectionHeader => _parseSectionHeader(
        id: id,
        enabled: enabled,
        data: data,
      ),
      HomeBlockType.brandCarousel => _parseBrandCarousel(
        id: id,
        enabled: enabled,
        data: data,
      ),
      HomeBlockType.promoStrip => _parsePromoStrip(
        id: id,
        enabled: enabled,
        data: data,
      ),
      HomeBlockType.couponBanner => _parseCouponBanner(
        id: id,
        enabled: enabled,
        data: data,
      ),
      HomeBlockType.countdown => _parseCountdown(
        id: id,
        enabled: enabled,
        data: data,
      ),
      HomeBlockType.videoBanner => _parseVideoBanner(
        id: id,
        enabled: enabled,
        data: data,
      ),
      HomeBlockType.textBlock => _parseTextBlock(
        id: id,
        enabled: enabled,
        data: data,
      ),
      HomeBlockType.divider => _parseDivider(
        id: id,
        enabled: enabled,
        data: data,
      ),
      HomeBlockType.spacer => _parseSpacer(
        id: id,
        enabled: enabled,
        data: data,
      ),
      HomeBlockType.quickLinks => _parseQuickLinks(
        id: id,
        enabled: enabled,
        data: data,
      ),
      HomeBlockType.bannerGrid => _parseBannerGrid(
        id: id,
        enabled: enabled,
        data: data,
      ),
    };
  }

  static Map<String, dynamic> _localizedHeadings(
    Map<String, dynamic> source,
    String? locale,
  ) {
    final language = locale?.toLowerCase().split(RegExp('[-_]')).first;
    final data = Map<String, dynamic>.of(source);
    for (final field in const ['title', 'subtitle']) {
      // Validate every translation, even when another language is displayed.
      for (final code in const ['ar', 'en']) {
        final key = '${field}_$code';
        final value = source[key];
        if (value != null && (value is! String || value.runes.length > 2000)) {
          throw FormatException('Invalid home heading translation: $key');
        }
      }
      // Keep validation of the original scalar contract before applying an
      // optional translation. Never modify the shared saved payload.
      _optionalString(source, field);
      if (language == 'ar' || language == 'en') {
        final value = source['${field}_$language'] as String?;
        if (value != null && value.trim().isNotEmpty) {
          data[field] = value.trim();
        }
      }
    }
    return data;
  }

  static AppHeaderBlock _parseAppHeader({
    required String id,
    required bool enabled,
    required Map<String, dynamic> data,
  }) {
    final String layout = _optionalString(data, 'layout') ?? 'center';
    if (!const <String>{'center', 'start', 'end'}.contains(layout)) {
      throw FormatException('Unsupported app header layout: $layout');
    }
    final String searchStyle = _optionalString(data, 'search_style') ?? 'icon';
    if (searchStyle != 'icon' && searchStyle != 'bar') {
      throw FormatException('Unsupported app header search style: $searchStyle');
    }
    final String shadow = _optionalString(data, 'shadow') ?? 'subtle';
    if (!const <String>{'none', 'subtle', 'strong'}.contains(shadow)) {
      throw FormatException('Unsupported app header shadow: $shadow');
    }
    final String accountStyle =
        _optionalString(data, 'account_style') ?? 'icon';
    if (!const <String>{'icon', 'filled', 'avatar'}.contains(accountStyle)) {
      throw FormatException('Unsupported account icon style: $accountStyle');
    }
    return AppHeaderBlock(
      id: id,
      enabled: enabled,
      presentation: _parsePresentation(data),
      logoUrl: _optionalUrl(data, 'logo_url'),
      title: _requiredString(data, 'title'),
      subtitle: _optionalString(data, 'subtitle'),
      layout: layout,
      height: _boundedDouble(
        data,
        'height',
        fallback: 64,
        minimum: 48,
        maximum: 120,
      ),
      logoHeight: _boundedDouble(
        data,
        'logo_height',
        fallback: 38,
        minimum: 20,
        maximum: 80,
      ),
      showSearch: _optionalBool(data, 'show_search', fallback: true),
      showCart: _optionalBool(data, 'show_cart', fallback: true),
      showAccount: _optionalBool(data, 'show_account', fallback: false),
      titleColor: _hexColor(data, 'title_color', fallback: '#1F2933'),
      iconColor: _hexColor(data, 'icon_color', fallback: '#1F2933'),
      backgroundColor: _hexColor(data, 'background_color', fallback: '#FFFFFF'),
      searchStyle: searchStyle,
      searchPlaceholder:
          _optionalString(data, 'search_placeholder') ?? 'Search products',
      searchBackground:
          _hexColor(data, 'search_background', fallback: '#F1F3F4'),
      searchTextColor:
          _hexColor(data, 'search_text_color', fallback: '#5F6368'),
      sticky: _optionalBool(data, 'sticky', fallback: true),
      shadow: shadow,
      borderRadius: _boundedDouble(data, 'border_radius', fallback: 0, minimum: 0, maximum: 40),
      horizontalPadding: _boundedDouble(data, 'horizontal_padding', fallback: 12, minimum: 0, maximum: 32),
      iconSize: _boundedDouble(data, 'icon_size', fallback: 24, minimum: 16, maximum: 40),
      iconGap: _boundedDouble(data, 'icon_gap', fallback: 4, minimum: 0, maximum: 24),
      iconBackground: _hexColor(data, 'icon_background', fallback: '#FFFFFF'),
      iconRadius: _boundedDouble(data, 'icon_radius', fallback: 12, minimum: 0, maximum: 30),
      showWishlist: _optionalBool(data, 'show_wishlist', fallback: false),
      searchHeight: _boundedDouble(data, 'search_height', fallback: 40, minimum: 32, maximum: 64),
      searchRadius: _boundedDouble(data, 'search_radius', fallback: 14, minimum: 0, maximum: 32),
      searchBorderWidth: _boundedDouble(data, 'search_border_width', fallback: 0, minimum: 0, maximum: 6),
      searchBorderColor: _hexColor(data, 'search_border_color', fallback: '#DDE3E8'),
      searchIconColor: _hexColor(data, 'search_icon_color', fallback: '#5F6368'),
      showVoiceSearch: _optionalBool(data, 'show_voice_search', fallback: false),
      accountStyle: accountStyle,
      showAccountLabel: _optionalBool(data, 'show_account_label', fallback: false),
      accountLabel: _optionalString(data, 'account_label') ?? 'Account',
      accountIconSize: _boundedDouble(data, 'account_icon_size', fallback: 24, minimum: 16, maximum: 40),
    );
  }

  static HeroSliderBlock _parseHeroSlider({
    required String id,
    required bool enabled,
    required Map<String, dynamic> data,
  }) {
	final List<Map<String, dynamic>> items = _requiredMapList(data, 'items');
	final String imageFit = _optionalString(data, 'image_fit') ?? 'cover';
	final String overlayPosition =
		_optionalString(data, 'overlay_position') ?? 'start';
	final String indicatorStyle =
		_optionalString(data, 'indicator_style') ?? 'pill';
	final String savedIndicatorPosition =
		_optionalString(data, 'indicator_position') ?? 'below';
	// Central Builder saves this placement as "inside". Older WordPress
	// layouts call the same placement "image_bottom"; render both identically.
	final String indicatorPosition = savedIndicatorPosition == 'inside'
		? 'image_bottom'
		: savedIndicatorPosition;
	if (!const <String>{'cover', 'contain'}.contains(imageFit)) {
	  throw FormatException('Unsupported hero image fit: $imageFit');
	}
	if (!const <String>{'start', 'center', 'end'}.contains(overlayPosition)) {
	  throw FormatException('Unsupported hero overlay position: $overlayPosition');
	}
	if (!const <String>{'pill', 'dots'}.contains(indicatorStyle)) {
	  throw FormatException('Unsupported hero indicator style: $indicatorStyle');
	}
	if (!const <String>{'below', 'image_bottom'}.contains(indicatorPosition)) {
	  throw FormatException('Unsupported hero indicator position: $indicatorPosition');
	}

    if (items.isEmpty) {
      throw const FormatException(
        'Hero slider must contain at least one item.',
      );
    }

    return HeroSliderBlock(
      id: id,
      enabled: enabled,
      presentation: _parsePresentation(data),
      items: List<HeroSlide>.unmodifiable(items.map(_parseHeroSlide)),
      aspectRatio: _positiveDouble(data, 'aspect_ratio', fallback: 1.8),
      autoPlay: _optionalBool(data, 'auto_play', fallback: true),
      intervalMilliseconds: _positiveInt(data, 'interval_ms', fallback: 4500),
      borderRadius: _boundedDouble(data, 'border_radius', fallback: 24, minimum: 0, maximum: 48),
      horizontalPadding: _boundedDouble(data, 'horizontal_padding', fallback: 16, minimum: 0, maximum: 32),
      imageFit: imageFit,
      overlayPosition: overlayPosition,
      overlayStrength: _boundedDouble(data, 'overlay_strength', fallback: 72, minimum: 0, maximum: 95),
      textColor: _hexColor(data, 'text_color', fallback: '#FFFFFF'),
      showIndicators: _optionalBool(data, 'show_indicators', fallback: true),
      indicatorStyle: indicatorStyle,
      indicatorPosition: indicatorPosition,
    );
  }

  static HeroSlide _parseHeroSlide(Map<String, dynamic> json) {
    final String buttonPosition =
        _optionalString(json, 'button_position') ?? 'center_bottom';
    if (!const <String>{'left', 'center', 'right', 'center_bottom'}
        .contains(buttonPosition)) {
      throw FormatException('Unsupported hero button position: $buttonPosition');
    }

    return HeroSlide(
      id: _requiredString(json, 'id'),
      imageUrl: _requiredUrl(json, 'image_url'),
      title: _optionalString(json, 'title'),
      subtitle: _optionalString(json, 'subtitle'),
      buttonLabel: _optionalString(json, 'button_label'),
      buttonPosition: buttonPosition,
      action: _parseAction(json['action']),
    );
  }

  static CategoryGridBlock _parseCategoryGrid({
    required String id,
    required bool enabled,
    required Map<String, dynamic> data,
  }) {
    final List<Map<String, dynamic>> items = _requiredMapList(data, 'items');
	final String layout = _optionalString(data, 'layout') ?? 'grid';
	final String imageShape =
		_optionalString(data, 'image_shape') ?? 'rounded';
	if (!const <String>{'grid', 'compact', 'cards', 'carousel', 'editorial_mosaic', 'full_width_banners'}.contains(layout)) {
	  throw FormatException('Unsupported category layout: $layout');
	}
	if (!const <String>{'circle', 'rounded', 'square'}.contains(imageShape)) {
	  throw FormatException('Unsupported category image shape: $imageShape');
	}

    return CategoryGridBlock(
      id: id,
      enabled: enabled,
      presentation: _parsePresentation(data),
      title: _optionalString(data, 'title'),
      subtitle: _optionalString(data, 'subtitle'),
      items: List<CategoryItem>.unmodifiable(items.map(_parseCategoryItem)),
      columns: _boundedInt(
        data,
        'columns',
        fallback: 4,
        minimum: 2,
        maximum: 6,
      ),
      showNames: _optionalBool(data, 'show_names', fallback: true),
      layout: layout,
      itemsAlignment: _enumString(data, 'items_alignment', const <String>{'right', 'center', 'left'}, fallback: 'right'),
      imageShape: imageShape,
      imageSize: _boundedDouble(data, 'image_size', fallback: 78, minimum: 48, maximum: 140),
      gap: _boundedDouble(data, 'gap', fallback: 12, minimum: 0, maximum: 32),
      rowGap: _boundedDouble(data, 'row_gap', fallback: _boundedDouble(data, 'gap', fallback: 12, minimum: 0, maximum: 32), minimum: 0, maximum: 80),
      labelSize: _boundedDouble(data, 'label_size', fallback: 13, minimum: 10, maximum: 22),
      labelWeight: _boundedInt(data, 'label_weight', fallback: 700, minimum: 400, maximum: 700),
      labelColor: _hexColor(data, 'label_color', fallback: '#1F2933'),
    );
  }

  static CategoryItem _parseCategoryItem(Map<String, dynamic> json) {
    return CategoryItem(
      id: _requiredInt(json, 'id'),
      name: _requiredString(json, 'name'),
      imageUrl: _requiredUrl(json, 'image_url'),
      action: _parseAction(json['action']),
    );
  }

  static ImageBannerBlock _parseImageBanner({
    required String id,
    required bool enabled,
    required Map<String, dynamic> data,
  }) {
    final String imageFit = _optionalString(data, 'image_fit') ?? 'cover';
    if (!const <String>{'cover', 'contain'}.contains(imageFit)) {
      throw FormatException('Unsupported image banner fit: $imageFit');
    }
    return ImageBannerBlock(
      id: id,
      enabled: enabled,
      presentation: _parsePresentation(data),
      imageUrl: _requiredUrl(data, 'image_url'),
      aspectRatio: _positiveDouble(data, 'aspect_ratio', fallback: 2.4),
      borderRadius: _nonNegativeDouble(data, 'border_radius', fallback: 16),
      semanticLabel: _optionalString(data, 'semantic_label'),
      title: _optionalString(data, 'title'),
      subtitle: _optionalString(data, 'subtitle'),
      buttonLabel: _optionalString(data, 'button_label'),
      imageFit: imageFit,
      overlayStrength: _boundedDouble(data, 'overlay_strength', fallback: 0, minimum: 0, maximum: 95),
      textColor: _hexColor(data, 'text_color', fallback: '#FFFFFF'),
      action: _parseAction(data['action']),
    );
  }

  static QuickLinksBlock _parseQuickLinks({
    required String id,
    required bool enabled,
    required Map<String, dynamic> data,
  }) {
    final String layout = _optionalString(data, 'layout') ?? 'carousel';
    final String imageShape = _optionalString(data, 'image_shape') ?? 'circle';
    if (!const <String>{'carousel', 'grid', 'service'}.contains(layout)) {
      throw FormatException('Unsupported quick links layout: $layout');
    }
    if (!const <String>{'circle', 'rounded', 'square'}.contains(imageShape)) {
      throw FormatException('Unsupported quick links shape: $imageShape');
    }
    final arrowGap = _optionalBoundedDouble(
      data, 'arrow_gap', minimum: 0, maximum: 24,
    );
    if (arrowGap != null && !arrowGap.isFinite) {
      throw const FormatException('Invalid Quick Links arrow gap.');
    }
    return QuickLinksBlock(
      id: id,
      enabled: enabled,
      presentation: _parsePresentation(data),
      title: _optionalString(data, 'title'),
      subtitle: _optionalString(data, 'subtitle'),
      layout: layout,
      columns: _boundedInt(
        data,
        'columns',
        fallback: 4,
        minimum: 2,
        maximum: 6,
      ),
      imageShape: imageShape,
      itemSize: _boundedDouble(
        data,
        'item_size',
        fallback: 76,
        minimum: 48,
        maximum: 140,
      ),
      gap: _boundedDouble(data, 'gap', fallback: 12, minimum: 0, maximum: 32),
      showLabels: _optionalBool(data, 'show_labels', fallback: true),
      labelColor: _hexColor(data, 'label_color', fallback: '#1F2933'),
      labelSize: _boundedDouble(
        data,
        'label_size',
        fallback: 13,
        minimum: 10,
        maximum: 22,
      ),
      labelWeight: _boundedInt(
        data,
        'label_weight',
        fallback: 700,
        minimum: 400,
        maximum: 700,
      ),
      showArrows: _optionalBool(data, 'show_arrows', fallback: false),
      arrowStyle:
          const <String>{
            'circle',
            'rounded',
            'plain',
          }.contains(data['arrow_style'])
          ? data['arrow_style'] as String
          : 'circle',
      arrowPosition:
          const <String>{'sides', 'top', 'bottom'}.contains(data['arrow_position'])
          ? data['arrow_position'] as String
          : 'sides',
      arrowPlacement: const {'inside', 'outside'}.contains(data['arrow_placement'])
          ? data['arrow_placement'] as String
          : null,
      arrowGap: arrowGap,
      arrowSize: _boundedDouble(
        data,
        'arrow_size',
        fallback: 22,
        minimum: 16,
        maximum: 32,
      ),
      arrowColor: _hexColor(data, 'arrow_color', fallback: '#1F2933'),
      arrowBackground: _hexColor(data, 'arrow_background', fallback: '#FFFFFF'),
      showDots: _optionalBool(data, 'show_dots', fallback: false),
      autoPlay: _optionalBool(data, 'auto_play', fallback: false),
      intervalMilliseconds: _boundedInt(
        data,
        'interval_ms',
        fallback: 4500,
        minimum: 2000,
        maximum: 15000,
      ),
      loop: _optionalBool(data, 'loop', fallback: true),
      items: List<QuickLinkItem>.unmodifiable(
        _requiredMapList(data, 'items').map(_parseQuickLinkItem),
      ),
    );
  }

  static QuickLinkItem _parseQuickLinkItem(Map<String, dynamic> json) {
    return QuickLinkItem(
      id: _requiredString(json, 'id'),
      imageUrl: _requiredUrl(json, 'image_url'),
      label: _requiredString(json, 'label'),
      subtitle: _optionalString(json, 'subtitle'),
      action: _parseAction(json['action']),
    );
  }

  static BannerGridBlock _parseBannerGrid({
    required String id,
    required bool enabled,
    required Map<String, dynamic> data,
  }) {
    final String layout = _optionalString(data, 'layout') ?? 'equal';
    final String imageFit = _optionalString(data, 'image_fit') ?? 'cover';
    if (!const <String>{'equal', 'featured', 'mosaic', 'carousel'}.contains(layout)) {
      throw FormatException('Unsupported banner grid layout: $layout');
    }
    if (!const <String>{'cover', 'contain'}.contains(imageFit)) {
      throw FormatException('Unsupported banner grid image fit: $imageFit');
    }
    return BannerGridBlock(
      id: id,
      enabled: enabled,
      presentation: _parsePresentation(data),
      title: _optionalString(data, 'title'),
      subtitle: _optionalString(data, 'subtitle'),
      layout: layout,
      columns: _boundedInt(data, 'columns', fallback: 2, minimum: 1, maximum: 3),
      gap: _boundedDouble(data, 'gap', fallback: 10, minimum: 0, maximum: 32),
      aspectRatio: _boundedDouble(data, 'aspect_ratio', fallback: 1, minimum: 0.45, maximum: 5),
      borderRadius: _boundedDouble(data, 'border_radius', fallback: 16, minimum: 0, maximum: 48),
      imageFit: imageFit,
      overlayStrength: _boundedDouble(data, 'overlay_strength', fallback: 35, minimum: 0, maximum: 90),
      textColor: _hexColor(data, 'text_color', fallback: '#FFFFFF'),
      buttonColor: _hexColor(data, 'button_color', fallback: '#FFFFFF'),
      buttonTextColor: _hexColor(data, 'button_text_color', fallback: '#111111'),
      items: List<BannerGridItem>.unmodifiable(
        _requiredMapList(data, 'items').map(_parseBannerGridItem),
      ),
    );
  }

  static BannerGridItem _parseBannerGridItem(Map<String, dynamic> json) {
    return BannerGridItem(
      id: _requiredString(json, 'id'),
      imageUrl: _requiredUrl(json, 'image_url'),
      title: _optionalString(json, 'title'),
      subtitle: _optionalString(json, 'subtitle'),
      buttonLabel: _optionalString(json, 'button_label'),
      action: _parseAction(json['action']),
    );
  }

  static ProductCarouselBlock _parseProductCarousel({
    required String id,
    required bool enabled,
    required Map<String, dynamic> data,
  }) {
    final String cardStyle = _optionalString(data, 'card_style') ?? 'outlined';
    if (!const <String>{'outlined', 'elevated', 'minimal', 'no_shadow'}.contains(cardStyle)) {
      throw FormatException('Unsupported product card style: $cardStyle');
    }
    return ProductCarouselBlock(
      id: id,
      enabled: enabled,
      presentation: _parsePresentation(data),
      title: _optionalString(data, 'title'),
      subtitle: _optionalString(data, 'subtitle'),
      items: _parseProducts(data),
      showViewAll: _optionalBool(data, 'show_view_all', fallback: false),
      viewAllLabel: _optionalString(data, 'view_all_label'),
      viewAllAction: _parseAction(data['view_all_action']),
      cardStyle: cardStyle,
      itemWidth: _boundedDouble(data, 'item_width', fallback: 168, minimum: 110, maximum: 260),
      imageRatio: _boundedDouble(data, 'image_ratio', fallback: 1, minimum: 0.6, maximum: 1.8),
      cardRadius: _boundedDouble(data, 'card_radius', fallback: 20, minimum: 0, maximum: 40),
      showName: _optionalBool(data, 'show_name', fallback: true),
      showPrice: _optionalBool(data, 'show_price', fallback: true),
      showRegularPrice: _optionalBool(data, 'show_regular_price', fallback: true),
      showBadge: _optionalBool(data, 'show_badge', fallback: true),
      showRating: _optionalBool(data, 'show_rating', fallback: false),
      quickAddEnabled: _optionalBool(
        data,
        'quick_add_enabled',
        fallback: true,
      ),
      contentBottomPadding: _boundedDouble(
        data,
        'content_bottom_padding',
        fallback: 12,
        minimum: 0,
        maximum: 32,
      ),
      imageSwipeEnabled: _optionalBool(
        data,
        'enable_image_swipe',
        fallback: false,
      ),
      quickAddAppearance: _parseQuickAddAppearance(data),
	  wishlistAppearance: _parseWishlistAppearance(data),
      cardOutlineColor: _optionalSafeHexColor(data, 'card_outline_color'),
      cardOutlineWidth: _boundedDouble(data, 'card_outline_width', fallback: 1, minimum: 0, maximum: 6),
    );
  }

  static ProductGridBlock _parseProductGrid({
    required String id,
    required bool enabled,
    required Map<String, dynamic> data,
  }) {
    if (data.containsKey('catalog_settings') && data['catalog_settings'] is! Map) {
      throw const FormatException('Invalid Catalog Product Grid settings.');
    }
    final layout = data.containsKey('layout') ? data['layout'] : 'grid';
    if (layout is! String || !const {'grid', 'carousel'}.contains(layout)) {
      throw FormatException('Unsupported product layout: $layout');
    }
    final String cardStyle = _optionalString(data, 'card_style') ?? 'outlined';
    if (!const <String>{'outlined', 'elevated', 'minimal', 'no_shadow'}.contains(cardStyle)) {
      throw FormatException('Unsupported product card style: $cardStyle');
    }
    String viewAllOption(String key, String fallback, Set<String> allowed) {
      if (!data.containsKey(key)) return fallback;
      final value = data[key];
      if (value is! String || !allowed.contains(value)) {
        throw FormatException('Unsupported Product Grid $key: $value');
      }
      return value;
    }

    return ProductGridBlock(
      id: id,
      loadAll: data['limit'] == 'all',
      catalogSettings: data['catalog_settings'] is Map
          ? Map<String, dynamic>.unmodifiable(
              <String, dynamic>{
                ...Map<String, dynamic>.from(data['catalog_settings'] as Map),
                for (final key in const ['show_arrows', 'arrow_style', 'arrow_position', 'arrow_placement', 'arrow_gap', 'arrow_size', 'arrow_color', 'arrow_background'])
                  if (data.containsKey(key)) key: data[key],
              },
            )
          : null,
      productLimit: data['limit'] == 'all'
          ? null
          : _boundedInt(data, 'limit', fallback: 8, minimum: 1, maximum: 1000),
      catalogQuery: data['catalog_query'] is Map
          ? Map<String, dynamic>.unmodifiable(
              Map<String, dynamic>.from(data['catalog_query'] as Map),
            )
          : const {},
      layout: layout,
      itemWidth: _boundedDouble(data, 'item_width', fallback: 168, minimum: 110, maximum: 260),
      source: _optionalString(data, 'source') ?? 'latest',
      categoryId: int.tryParse('${data['category_id'] ?? 0}') ?? 0,
      productIds: List<int>.unmodifiable(
        '${data['product_ids'] ?? ''}'
            .split(RegExp(r'[\s,]+'))
            .map(int.tryParse)
            .whereType<int>()
            .where((id) => id > 0),
      ),
      enabled: enabled,
      presentation: _parsePresentation(data),
      title: _optionalString(data, 'title'),
      subtitle: _optionalString(data, 'subtitle'),
      items: _parseProducts(data),
      columns: _boundedInt(
        data,
        'columns',
		fallback: 2,
		minimum: 1,
        maximum: 4,
      ),
      showViewAll: _optionalBool(data, 'show_view_all', fallback: false),
      viewAllLabel: _optionalString(data, 'view_all_label'),
      viewAllAction: _parseAction(data['view_all_action']),
      viewAllPosition: viewAllOption('view_all_position', 'bottom', {
        'top',
        'bottom',
      }),
      viewAllAlignment: viewAllOption('view_all_alignment', 'center', {
        'start',
        'center',
        'end',
      }),
      viewAllStyle: viewAllOption('view_all_style', 'text', {
        'text',
        'filled',
        'outlined',
      }),
      viewAllShape: viewAllOption('view_all_shape', 'pill', {
        'rectangle',
        'rounded',
        'pill',
      }),
      cardStyle: cardStyle,
      imageRatio: _boundedDouble(data, 'image_ratio', fallback: 1, minimum: 0.6, maximum: 1.8),
      cardRadius: _boundedDouble(data, 'card_radius', fallback: 20, minimum: 0, maximum: 40),
      showName: _optionalBool(data, 'show_name', fallback: true),
      showPrice: _optionalBool(data, 'show_price', fallback: true),
      showRegularPrice: _optionalBool(data, 'show_regular_price', fallback: true),
      showBadge: _optionalBool(data, 'show_badge', fallback: true),
      showRating: _optionalBool(data, 'show_rating', fallback: false),
      quickAddEnabled: _optionalBool(
        data,
        'quick_add_enabled',
        fallback: true,
      ),
      contentBottomPadding: _boundedDouble(
        data,
        'content_bottom_padding',
        fallback: 12,
        minimum: 0,
        maximum: 32,
      ),
      imageSwipeEnabled: _optionalBool(
        data,
        'enable_image_swipe',
        fallback: false,
      ),
      quickAddAppearance: _parseQuickAddAppearance(data),
	  wishlistAppearance: _parseWishlistAppearance(data),
      cardOutlineColor: _optionalSafeHexColor(data, 'card_outline_color'),
      cardOutlineWidth: _boundedDouble(data, 'card_outline_width', fallback: 1, minimum: 0, maximum: 6),
    );
  }

  static ProductQuickAddAppearance _parseQuickAddAppearance(
    Map<String, dynamic> data,
  ) {
    return ProductQuickAddAppearance(
      iconVariant: _optionalString(data, 'quick_add_icon_variant') ?? 'bag',
      iconStyle: _optionalString(data, 'quick_add_icon_style') ?? 'outline',
      iconSize: _boundedDouble(
        data,
        'quick_add_icon_size',
        fallback: 22,
        minimum: 10,
        maximum: 36,
      ),
      iconColor: _quickAddColor(_optionalString(data, 'quick_add_icon_color')),
      showBackground: _optionalBool(
        data,
        'quick_add_show_background',
        fallback: true,
      ),
      backgroundColor: _quickAddColor(
        _optionalString(data, 'quick_add_background_color'),
      ),
      backgroundRadius: _boundedDouble(
        data,
        'quick_add_radius',
        fallback: 24,
        minimum: 0,
        maximum: 40,
      ),
	  backgroundSize: _boundedDouble(
		data,
		'quick_add_background_size',
		fallback: 40,
		minimum: 10,
		maximum: 64,
	  ),
      position: _productActionPosition(
        _optionalString(data, 'quick_add_position'),
        fallback: 'bottom_end',
      ),
    );
  }

  static ProductWishlistAppearance _parseWishlistAppearance(Map<String, dynamic> data) {
	  return ProductWishlistAppearance(
		enabled: _optionalBool(data, 'show_wishlist', fallback: false),
		iconVariant: _optionalString(data, 'product_wishlist_icon_variant') ?? 'heart',
		iconStyle: _optionalString(data, 'product_wishlist_icon_style') ?? 'outline',
		iconSize: _boundedDouble(data, 'product_wishlist_icon_size', fallback: 20, minimum: 10, maximum: 36),
		iconColor: _quickAddColor(_optionalString(data, 'product_wishlist_icon_color')),
		showBackground: _optionalBool(data, 'product_wishlist_show_background', fallback: true),
		backgroundColor: _quickAddColor(_optionalString(data, 'product_wishlist_background_color')),
		backgroundSize: _boundedDouble(data, 'product_wishlist_background_size', fallback: 40, minimum: 20, maximum: 64),
		backgroundRadius: _boundedDouble(data, 'product_wishlist_radius', fallback: 24, minimum: 0, maximum: 40),
		position: _productActionPosition(
		  _optionalString(data, 'product_wishlist_position'),
		  fallback: 'top_end',
		),
	  );
	}

  static BundleCollectionBlock _parseBundleCollection({
    required String id,
    required bool enabled,
    required Map<String, dynamic> data,
  }) {
    final String layout = _optionalString(data, 'layout') ?? 'carousel';
    if (!const <String>{'carousel', 'grid', 'banner'}.contains(layout)) {
      throw FormatException('Unsupported bundle layout: $layout');
    }
    final String ctaMode = _optionalString(data, 'cta_mode') ?? 'auto';
    if (!const <String>{'auto', 'add', 'customize'}.contains(ctaMode)) {
      throw FormatException('Unsupported bundle action mode: $ctaMode');
    }

    return BundleCollectionBlock(
      id: id,
      enabled: enabled,
      presentation: _parsePresentation(data),
      title: _optionalString(data, 'title'),
      subtitle: _optionalString(data, 'subtitle'),
      layout: layout,
      columns: _boundedInt(
        data,
        'columns',
        fallback: 2,
        minimum: 1,
        maximum: 3,
      ),
      showImage: _optionalBool(data, 'show_image', fallback: true),
      showPrice: _optionalBool(data, 'show_price', fallback: true),
      showDiscount: _optionalBool(data, 'show_discount', fallback: true),
      ctaMode: ctaMode,
      cardRadius: _boundedDouble(
        data,
        'card_radius',
        fallback: 16,
        minimum: 0,
        maximum: 40,
      ),
      items: _requiredMapList(
        data,
        'items',
      ).map(_parseBundleItem).toList(growable: false),
    );
  }

  static HomeBundleItem _parseBundleItem(Map<String, dynamic> json) {
    final List<int> productIds = (json['product_ids'] is List
            ? json['product_ids'] as List<dynamic>
            : const <dynamic>[])
        .map((dynamic value) => int.tryParse('$value') ?? 0)
        .where((int value) => value > 0)
        .toList(growable: false);
    return HomeBundleItem(
      id: _requiredString(json, 'id'),
      productId: _boundedInt(
        json,
        'product_id',
        fallback: 0,
        minimum: 0,
        maximum: 2147483647,
      ),
      name: _requiredString(json, 'name'),
      description: _optionalString(json, 'description') ?? '',
      type: _optionalString(json, 'type') ?? 'fixed',
      imageUrl: _optionalUrl(json, 'image_url'),
      pricing: _optionalString(json, 'pricing') ?? 'none',
      discountValue: _boundedDouble(
        json,
        'discount_value',
        fallback: 0,
        minimum: 0,
        maximum: 1000000000,
      ),
      minimumItems: _boundedInt(
        json,
        'minimum_items',
        fallback: 1,
        minimum: 1,
        maximum: 100,
      ),
      maximumItems: _boundedInt(
        json,
        'maximum_items',
        fallback: 2,
        minimum: 1,
        maximum: 100,
      ),
      productIds: productIds,
      ctaLabel: _optionalString(json, 'cta_label') ?? 'Choose bundle',
      action: _parseAction(json['action']) ??
          HomeAction(type: 'bundle', value: _requiredString(json, 'id')),
    );
  }

  static String _productActionPosition(String? value, {required String fallback}) {
    const Set<String> allowed = <String>{
      'top_start',
      'top_end',
      'bottom_start',
      'bottom_end',
    };
    return allowed.contains(value) ? value! : fallback;
  }

  static Color? _quickAddColor(String? value) {
    final String hex = (value ?? '').replaceFirst('#', '');
    final int? parsed = int.tryParse(hex, radix: 16);
    return parsed == null || hex.length != 6
        ? null
        : Color(0xFF000000 | parsed);
  }

  static List<HomeProductItem> _parseProducts(Map<String, dynamic> data) {
    final List<Map<String, dynamic>> items = _requiredMapList(data, 'items');

    return List<HomeProductItem>.unmodifiable(items.map(_parseProductItem));
  }

  static HomeProductItem _parseProductItem(Map<String, dynamic> json) {
    return HomeProductItem(
      id: _requiredInt(json, 'id'),
      name: _requiredString(json, 'name'),
      // A catalog product may legitimately have no photo. Let the product
      // card show its existing image placeholder instead of dropping the
      // entire collection (and its editor focus target).
      imageUrl: _optionalUrl(json, 'image_url') ?? '',
      imageUrls: json['image_urls'] is List
          ? (json['image_urls'] as List)
                .map((dynamic value) => '$value'.trim())
                .where((String value) => Uri.tryParse(value)?.hasScheme ?? false)
                .toList(growable: false)
          : const <String>[],
      price: _requiredNumericString(json, 'price'),
      regularPrice: _optionalNumericString(json, 'regular_price'),
      currencyCode: _requiredString(json, 'currency_code'),
      currencySymbol: _requiredString(json, 'currency_symbol'),
      inStock: _optionalBool(json, 'in_stock', fallback: true),
      badge: _optionalString(json, 'badge'),
      rating: _boundedDouble(json, 'rating', fallback: 0, minimum: 0, maximum: 5),
      reviewCount: _boundedInt(json, 'review_count', fallback: 0, minimum: 0, maximum: 1000000000),
      discountPercent: _boundedInt(json, 'discount_percent', fallback: 0, minimum: 0, maximum: 100),
      action: _parseAction(json['action']),
    );
  }

  static SectionHeaderBlock _parseSectionHeader({
    required String id,
    required bool enabled,
    required Map<String, dynamic> data,
  }) {
    return SectionHeaderBlock(
      id: id,
      enabled: enabled,
      presentation: _parsePresentation(data),
      title: _requiredString(data, 'title'),
      subtitle: _optionalString(data, 'subtitle'),
      actionLabel: _optionalString(data, 'action_label'),
      action: _parseAction(data['action']),
    );
  }

  static BrandCarouselBlock _parseBrandCarousel({
    required String id,
    required bool enabled,
    required Map<String, dynamic> data,
  }) {
    final List<Map<String, dynamic>> items = _requiredMapList(data, 'items');
	final String layout = _optionalString(data, 'layout') ?? 'carousel';
	final String imageShape =
		_optionalString(data, 'image_shape') ?? 'rounded';
	if (!const <String>{'carousel', 'grid'}.contains(layout)) {
	  throw FormatException('Unsupported brand layout: $layout');
	}
	if (!const <String>{'circle', 'rounded', 'square'}.contains(imageShape)) {
	  throw FormatException('Unsupported brand image shape: $imageShape');
	}

    return BrandCarouselBlock(
      id: id,
      enabled: enabled,
      presentation: _parsePresentation(data),
      title: _optionalString(data, 'title'),
      subtitle: _optionalString(data, 'subtitle'),
      items: items.map(_parseBrandItem).toList(growable: false),
      itemWidth: _positiveDouble(data, 'item_width', fallback: 92),
      layout: layout,
      columns: _boundedInt(data, 'columns', fallback: 4, minimum: 2, maximum: 6),
      imageShape: imageShape,
      showNames: _optionalBool(data, 'show_names', fallback: true),
      gap: _boundedDouble(data, 'gap', fallback: 12, minimum: 0, maximum: 32),
    );
  }

  static BrandItem _parseBrandItem(Map<String, dynamic> json) {
    return BrandItem(
      id: _requiredInt(json, 'id'),
      name: _requiredString(json, 'name'),
      logoUrl: _requiredUrl(json, 'logo_url'),
      action: _parseAction(json['action']),
    );
  }

  static PromoStripBlock _parsePromoStrip({
    required String id,
    required bool enabled,
    required Map<String, dynamic> data,
  }) {
    return PromoStripBlock(
      id: id,
      enabled: enabled,
      presentation: _parsePresentation(data),
      text: _requiredString(data, 'text'),
      backgroundColor: _hexColor(data, 'background_color', fallback: '#4f9f8f'),
      textColor: _hexColor(data, 'text_color', fallback: '#ffffff'),
      action: _parseAction(data['action']),
      width: _optionalBoundedDouble(data, 'width', minimum: 10, maximum: 100),
      height: _optionalBoundedDouble(data, 'height', minimum: 20, maximum: 240),
      enableTransition: _optionalBool(data, 'enable_transition', fallback: false),
      messages: _optionalStringList(data, 'messages'),
      transitionEffect: _enumString(data, 'transition_effect', const <String>{'fade', 'slide_up', 'slide_left', 'scale'}, fallback: 'fade'),
      changeEverySeconds: _boundedInt(data, 'change_every', fallback: 4, minimum: 1, maximum: 60),
      transitionDurationMilliseconds: _boundedInt(data, 'transition_duration', fallback: 500, minimum: 100, maximum: 5000),
    );
  }

  static CouponBannerBlock _parseCouponBanner({
    required String id,
    required bool enabled,
    required Map<String, dynamic> data,
  }) {
    return CouponBannerBlock(
      id: id,
      enabled: enabled,
      presentation: _parsePresentation(data),
      title: _optionalString(data, 'title'),
      description: _optionalString(data, 'description'),
      couponCode: _optionalString(data, 'coupon_code'),
      imageUrl: _optionalUrl(data, 'image_url'),
      backgroundColor:
          _hexColor(data, 'background_color', fallback: '#DCEEE8'),
      textColor: _hexColor(data, 'text_color', fallback: '#1F2933'),
      accentColor: _hexColor(data, 'accent_color', fallback: '#2F806E'),
      borderRadius: _boundedDouble(data, 'border_radius', fallback: 20, minimum: 0, maximum: 48),
      action: _parseAction(data['action']),
    );
  }

  static CountdownBlock _parseCountdown({
    required String id,
    required bool enabled,
    required Map<String, dynamic> data,
  }) {
    const Set<String> allowedVisibleUnits = <String>{
      'days',
      'days_hours',
      'days_hours_minutes',
      'days_hours_minutes_seconds',
    };
    final String? savedVisibleUnits = _optionalString(data, 'visible_units');
    if (savedVisibleUnits != null &&
        !allowedVisibleUnits.contains(savedVisibleUnits)) {
      throw FormatException(
        'Unsupported value for visible_units: $savedVisibleUnits',
      );
    }
    final String visibleUnits = savedVisibleUnits ?? '';
    final bool usesVisibleUnits = visibleUnits.isNotEmpty;
    return CountdownBlock(
      id: id,
      enabled: enabled,
      presentation: _parsePresentation(data),
      title: _optionalString(data, 'title'),
      endsAt: _optionalDateTime(data, 'ends_at'),
      expiredText: _optionalString(data, 'expired_text') ?? 'Offer ended',
      backgroundColor:
          _hexColor(data, 'background_color', fallback: '#FFFFFF'),
      textColor: _hexColor(data, 'text_color', fallback: '#1F2933'),
      boxColor: _hexColor(data, 'box_color', fallback: '#E9EEEC'),
      action: _parseAction(data['action']),
      showDays: usesVisibleUnits
          ? true
          : _optionalBool(data, 'show_days', fallback: true),
      showHours: usesVisibleUnits
          ? visibleUnits != 'days'
          : _optionalBool(data, 'show_hours', fallback: true),
      showMinutes: usesVisibleUnits
          ? visibleUnits == 'days_hours_minutes' ||
                visibleUnits == 'days_hours_minutes_seconds'
          : _optionalBool(data, 'show_minutes', fallback: true),
      showSeconds: usesVisibleUnits
          ? visibleUnits == 'days_hours_minutes_seconds'
          : _optionalBool(data, 'show_seconds', fallback: true),
      layoutStyle: _enumString(data, 'layout_style', const <String>{'cards', 'circles', 'flip_clock', 'minimal_inline', 'split_labels'}, fallback: 'cards'),
    );
  }

  static VideoBannerBlock _parseVideoBanner({
    required String id,
    required bool enabled,
    required Map<String, dynamic> data,
  }) {
    return VideoBannerBlock(
      id: id,
      enabled: enabled,
      presentation: _parsePresentation(data),
      videoUrl: _requiredUrl(data, 'video_url'),
      posterUrl: _optionalUrl(data, 'poster_url'),
      aspectRatio: _boundedDouble(
        data,
        'aspect_ratio',
		fallback: 1.8,
		minimum: 0.45,
        maximum: 4,
      ),
      autoPlay: _optionalBool(data, 'auto_play', fallback: false),
      muted: _optionalBool(data, 'muted', fallback: true),
      loop: _optionalBool(data, 'loop', fallback: false),
      action: _parseAction(data['action']),
    );
  }

  static TextBlock _parseTextBlock({
    required String id,
    required bool enabled,
    required Map<String, dynamic> data,
  }) {
    final String? title = _optionalString(data, 'title');
    final String? content = _optionalString(data, 'content');
    final String alignmentValue =
        _optionalString(data, 'alignment') ?? HomeTextAlignment.right.name;
    final HomeTextAlignment? alignment = HomeTextAlignment.tryParse(
      alignmentValue,
    );
	final String fontWeight =
		_optionalString(data, 'font_weight') ?? 'normal';

    if (title == null && content == null) {
      throw const FormatException(
        'Text block must contain a title or content.',
      );
    }

    if (alignment == null) {
      throw FormatException('Unsupported text alignment: $alignmentValue');
    }
	if (!const <String>{'normal', 'medium', 'bold'}.contains(fontWeight)) {
	  throw FormatException('Unsupported text block font weight: $fontWeight');
	}

    return TextBlock(
      id: id,
      enabled: enabled,
      presentation: _parsePresentation(data),
      title: title,
      content: content,
      alignment: alignment,
      backgroundColor: _optionalHexColor(data, 'background'),
      textColor: _hexColor(data, 'text_color', fallback: '#111111'),
      titleSize: _boundedDouble(data, 'title_size', fallback: 22, minimum: 12, maximum: 48),
      contentSize: _boundedDouble(data, 'content_size', fallback: 15, minimum: 10, maximum: 32),
      fontWeight: fontWeight,
    );
  }

  static DividerBlock _parseDivider({
    required String id,
    required bool enabled,
    required Map<String, dynamic> data,
  }) {
    return DividerBlock(
      id: id,
      enabled: enabled,
      presentation: _parsePresentation(data),
      color: _hexColor(data, 'color', fallback: '#e5e7eb'),
      thickness: _boundedDouble(
        data,
        'thickness',
        fallback: 1,
        minimum: 1,
        maximum: 10,
      ),
      margin: _boundedDouble(
        data,
        'margin',
        fallback: 16,
        minimum: 0,
        maximum: 100,
      ),
    );
  }

  static SpacerBlock _parseSpacer({
    required String id,
    required bool enabled,
    required Map<String, dynamic> data,
  }) {
    return SpacerBlock(
      id: id,
      enabled: enabled,
      presentation: _parsePresentation(data),
      height: _nonNegativeDouble(data, 'height', fallback: 16),
    );
  }

  static HomeAction? _parseAction(dynamic value) {
    if (value == null) {
      return null;
    }

    if (value is! Map) {
      throw const FormatException('Home action must be a JSON object.');
    }

    final Map<String, dynamic> json = Map<String, dynamic>.from(value);

    return HomeAction(
      type: _requiredString(json, 'type'),
      value: _requiredString(json, 'value'),
    );
  }

  static HomeBlockPresentation _parsePresentation(
    Map<String, dynamic> data,
  ) {
    final Map<String, dynamic> presentation = data['presentation'] is Map
        ? Map<String, dynamic>.from(data['presentation'] as Map)
        : const <String, dynamic>{};

    return HomeBlockPresentation(
      marginTop: _boundedDouble(
        presentation,
        'margin_top',
        fallback: 0,
        minimum: 0,
        maximum: 80,
      ),
      marginBottom: _boundedDouble(
        presentation,
        'margin_bottom',
        fallback: 0,
        minimum: 0,
        maximum: 80,
      ),
      spaceUp: _boundedDouble(
        presentation,
        'space_up',
        fallback: _boundedDouble(
          presentation,
          'padding_vertical',
          fallback: 0,
          minimum: 0,
          maximum: 40,
        ),
        minimum: 0,
        maximum: 80,
      ),
      spaceDown: _boundedDouble(
        presentation,
        'space_down',
        fallback: _boundedDouble(
          presentation,
          'padding_vertical',
          fallback: 0,
          minimum: 0,
          maximum: 40,
        ),
        minimum: 0,
        maximum: 80,
      ),
      marginHorizontal: _boundedDouble(
        presentation,
        'margin_horizontal',
        fallback: 0,
        minimum: 0,
        maximum: 40,
      ),
      paddingVertical: _boundedDouble(
        presentation,
        'padding_vertical',
        fallback: 0,
        minimum: 0,
        maximum: 40,
      ),
      paddingHorizontal: _boundedDouble(
        presentation,
        'padding_horizontal',
        fallback: 0,
        minimum: 0,
        maximum: 40,
      ),
      backgroundColor: _optionalHexColor(
        presentation,
        'background_color',
      ),
      borderRadius: _boundedDouble(
        presentation,
        'block_radius',
        fallback: 0,
        minimum: 0,
        maximum: 50,
      ),
      contentScale: _boundedDouble(
            presentation,
            'content_scale',
            fallback: 100,
            minimum: 80,
            maximum: 120,
          ) /
          100,
    );
  }

  static Map<String, dynamic> _requiredMap(
    Map<String, dynamic> json,
    String key,
  ) {
    final dynamic value = json[key];

    if (value is! Map) {
      throw FormatException('Missing or invalid object field: $key');
    }

    return Map<String, dynamic>.from(value);
  }

  static List<Map<String, dynamic>> _requiredMapList(
    Map<String, dynamic> json,
    String key,
  ) {
    final dynamic value = json[key];

    if (value is! List) {
      throw FormatException('Missing or invalid list field: $key');
    }

    return value
        .map((dynamic item) {
          if (item is! Map) {
            throw FormatException('Invalid item inside list field: $key');
          }

          return Map<String, dynamic>.from(item);
        })
        .toList(growable: false);
  }

  static String _requiredString(Map<String, dynamic> json, String key) {
    final dynamic value = json[key];

    if (value is! String) {
      throw FormatException('Missing or invalid string field: $key');
    }

    final String normalized = value.trim();

    if (normalized.isEmpty) {
      throw FormatException('String field cannot be empty: $key');
    }

    return normalized;
  }

  static String? _optionalString(Map<String, dynamic> json, String key) {
    final dynamic value = json[key];

    if (value == null) {
      return null;
    }

    if (value is! String) {
      throw FormatException('Invalid string field: $key');
    }

    final String normalized = value.trim();

    return normalized.isEmpty ? null : normalized;
  }

  static String _requiredNumericString(Map<String, dynamic> json, String key) {
    final dynamic value = json[key];

    if (value is num) {
      return value.toString();
    }

    if (value is String && value.trim().isNotEmpty) {
      return value.trim();
    }

    throw FormatException('Missing or invalid numeric string field: $key');
  }

  static String? _optionalNumericString(Map<String, dynamic> json, String key) {
    final dynamic value = json[key];

    if (value == null) {
      return null;
    }

    if (value is num) {
      return value.toString();
    }

    if (value is String) {
      final String normalized = value.trim();
      return normalized.isEmpty ? null : normalized;
    }

    throw FormatException('Invalid numeric string field: $key');
  }

  static int _requiredInt(Map<String, dynamic> json, String key) {
    final dynamic value = json[key];

    if (value is int) {
      return value;
    }

    if (value is num) {
      return value.toInt();
    }

    if (value is String) {
      final int? parsed = int.tryParse(value.trim());

      if (parsed != null) {
        return parsed;
      }
    }

    throw FormatException('Missing or invalid integer field: $key');
  }

  static int _positiveInt(
    Map<String, dynamic> json,
    String key, {
    required int fallback,
  }) {
    final dynamic value = json[key];

    if (value == null) {
      return fallback;
    }

    final int parsed = _requiredInt(json, key);

    if (parsed <= 0) {
      throw FormatException('Integer field must be greater than zero: $key');
    }

    return parsed;
  }

  static int _boundedInt(
    Map<String, dynamic> json,
    String key, {
    required int fallback,
    required int minimum,
    required int maximum,
  }) {
    final dynamic value = json[key];

    if (value == null) {
      return fallback;
    }

    final int parsed = _requiredInt(json, key);

    if (parsed < minimum || parsed > maximum) {
      throw FormatException(
        'Integer field $key must be between '
        '$minimum and $maximum.',
      );
    }

    return parsed;
  }

  static double _positiveDouble(
    Map<String, dynamic> json,
    String key, {
    required double fallback,
  }) {
    final dynamic value = json[key];

    if (value == null) {
      return fallback;
    }

    final double parsed = _requiredDouble(json, key);

    if (parsed <= 0) {
      throw FormatException('Number field must be greater than zero: $key');
    }

    return parsed;
  }

  static double _nonNegativeDouble(
    Map<String, dynamic> json,
    String key, {
    required double fallback,
  }) {
    final dynamic value = json[key];

    if (value == null) {
      return fallback;
    }

    final double parsed = _requiredDouble(json, key);

    if (parsed < 0) {
      throw FormatException('Number field cannot be negative: $key');
    }

    return parsed;
  }

  static double _boundedDouble(
    Map<String, dynamic> json,
    String key, {
    required double fallback,
    required double minimum,
    required double maximum,
  }) {
    final dynamic value = json[key];

    if (value == null) {
      return fallback;
    }

    final double parsed = _requiredDouble(json, key);

    if (parsed < minimum || parsed > maximum) {
      throw FormatException(
        'Number field $key must be between '
        '$minimum and $maximum.',
      );
    }

    return parsed;
  }

  static double? _optionalBoundedDouble(
    Map<String, dynamic> json,
    String key, {
    required double minimum,
    required double maximum,
  }) {
    final dynamic value = json[key];
    if (value == null || (value is String && value.trim().isEmpty)) {
      return null;
    }
    final double parsed = _requiredDouble(json, key);
    if (parsed < minimum || parsed > maximum) {
      throw FormatException('Number field $key must be between $minimum and $maximum.');
    }
    return parsed;
  }

  static String _enumString(
    Map<String, dynamic> json,
    String key,
    Set<String> allowed, {
    required String fallback,
  }) {
    final String value = _optionalString(json, key) ?? fallback;
    if (!allowed.contains(value)) {
      throw FormatException('Unsupported value for $key: $value');
    }
    return value;
  }

  static List<String> _optionalStringList(Map<String, dynamic> json, String key) {
    final dynamic value = json[key];
    if (value == null) return const <String>[];
    if (value is! List) throw FormatException('Invalid string list field: $key');
    return List<String>.unmodifiable(
      value
          .whereType<String>()
          .map((String item) => item.trim())
          .where((String item) => item.isNotEmpty),
    );
  }

  static double _requiredDouble(Map<String, dynamic> json, String key) {
    final dynamic value = json[key];

    if (value is num) {
      return value.toDouble();
    }

    if (value is String) {
      final double? parsed = double.tryParse(value.trim());

      if (parsed != null) {
        return parsed;
      }
    }

    throw FormatException('Missing or invalid number field: $key');
  }

  static bool _optionalBool(
    Map<String, dynamic> json,
    String key, {
    required bool fallback,
  }) {
    final dynamic value = json[key];

    if (value == null) {
      return fallback;
    }

    if (value is bool) {
      return value;
    }

    if (value is int) {
      if (value == 1) {
        return true;
      }

      if (value == 0) {
        return false;
      }
    }

    if (value is String) {
      final String normalized = value.trim().toLowerCase();

      if (normalized == 'true' || normalized == '1') {
        return true;
      }

      if (normalized == 'false' || normalized == '0') {
        return false;
      }
    }

    throw FormatException('Invalid boolean field: $key');
  }

  static String _requiredUrl(Map<String, dynamic> json, String key) {
    final String value = _requiredString(json, key);
    final Uri? uri = Uri.tryParse(value);

    if (uri == null ||
        !uri.hasScheme ||
        uri.host.isEmpty ||
        (uri.scheme != 'http' && uri.scheme != 'https')) {
      throw FormatException('Invalid URL field: $key');
    }

    return value;
  }

  static String? _optionalUrl(Map<String, dynamic> json, String key) {
    final String? value = _optionalString(json, key);

    if (value == null) {
      return null;
    }

    final Uri? uri = Uri.tryParse(value);

    if (uri == null ||
        !uri.hasScheme ||
        uri.host.isEmpty ||
        (uri.scheme != 'http' && uri.scheme != 'https')) {
      throw FormatException('Invalid URL field: $key');
    }

    return value;
  }

  static DateTime? _optionalDateTime(Map<String, dynamic> json, String key) {
    final String? value = _optionalString(json, key);

    if (value == null) {
      return null;
    }

    final DateTime? parsed = DateTime.tryParse(value);

    if (parsed == null) {
      throw FormatException('Invalid date field: $key');
    }

    return parsed.toUtc();
  }

  static String _hexColor(
    Map<String, dynamic> json,
    String key, {
    required String fallback,
  }) {
    final String? value = _optionalHexColor(json, key);

    return value ?? fallback;
  }

  static String? _optionalHexColor(Map<String, dynamic> json, String key) {
    final String? value = _optionalString(json, key);

    if (value == null) {
      return null;
    }

    final bool isValid = RegExp(
      r'^#[0-9a-fA-F]{3}([0-9a-fA-F]{3})?$',
    ).hasMatch(value);

    if (!isValid) {
      throw FormatException('Invalid hexadecimal color field: $key');
    }

    return value.toLowerCase();
  }

  /// Unlike [_optionalHexColor], an invalid value falls back to null instead
  /// of throwing, so one bad optional color never drops the whole block.
  static String? _optionalSafeHexColor(Map<String, dynamic> json, String key) {
    final dynamic value = json[key];

    if (value is! String) {
      return null;
    }

    final String normalized = value.trim();
    final bool isValid = RegExp(
      r'^#[0-9a-fA-F]{3}([0-9a-fA-F]{3})?$',
    ).hasMatch(normalized);

    return isValid ? normalized.toLowerCase() : null;
  }
}

