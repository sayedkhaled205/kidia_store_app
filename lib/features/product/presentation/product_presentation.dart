import 'package:flutter/material.dart';
import '../../catalog/domain/entities/catalog_money.dart';

Color productHeadingColor(BuildContext context) {
  final theme = Theme.of(context);
  return theme.textTheme.titleMedium?.color ?? theme.colorScheme.onSurface;
}

/// Translate only standard headings. The original option keys, values and
/// merchant-specific captions must survive a language change.
String productHeading(String label, bool arabic) {
  final key = label.trim().toLowerCase().replaceFirst(
    RegExp(r'^(?:attribute_)?pa_'),
    '',
  );
  return switch (key) {
    'size' ||
    'sizes' ||
    'مقاس' ||
    'المقاس' ||
    'المقاسات' ||
    'مقاسات' => arabic ? 'المقاس' : 'Size',
    'color' ||
    'colour' ||
    'colors' ||
    'colours' ||
    'لون' ||
    'اللون' ||
    'ألوان' ||
    'الألوان' ||
    'الوان' ||
    'الالوان' => arabic ? 'اللون' : 'Color',
    'quantity' || 'الكمية' || 'كمية' => arabic ? 'الكمية' : 'Quantity',
    'price' || 'السعر' || 'سعر' => arabic ? 'السعر' : 'Price',
    'overview' || 'نظرة عامة' => arabic ? 'نظرة عامة' : 'Overview',
    'variations' || 'options' || 'الخيارات' => arabic ? 'الخيارات' : 'Options',
    'reviews' || 'التقييمات' || 'المراجعات' => arabic ? 'التقييمات' : 'Reviews',
    'recommend' ||
    'recommendations' ||
    'نرشح لك' ||
    'الترشيحات' => arabic ? 'نرشح لك' : 'Recommend',
    'product details' ||
    'تفاصيل المنتج' => arabic ? 'تفاصيل المنتج' : 'Product Details',
    'description' || 'الوصف' => arabic ? 'الوصف' : 'Description',
    'brand' || 'العلامة التجارية' => arabic ? 'العلامة التجارية' : 'Brand',
    'product type' || 'نوع المنتج' => arabic ? 'نوع المنتج' : 'Product type',
    'material' || 'الخامة' => arabic ? 'الخامة' : 'Material',
    _ => label,
  };
}

/// Keep the store's decimal precision. Never convert the amount to a double
/// or change the currency of another store.
String productAmount(CatalogMoney money, bool arabic, {String? minor}) {
  final value = minor ?? money.priceMinor;
  if (money.currencyCode.trim().toUpperCase() != 'EGP') {
    return money.displayAmount(value);
  }
  final amount = money.decimalAmount(value);
  if (amount.isEmpty) return '';
  return arabic ? '$amount ج.م' : 'EGP $amount';
}
