import '../domain/privacy_page_block.dart';

// Optional localized copy for storefronts that only publish a short tagline.
// Scope each entry to the exact origin and published tagline. A new About
// page or an edited footer automatically takes precedence over this copy.
const _profiles = {
  'https://kidiastore.com': (
    tagline: 'كيديا ستور : ستور مخصص لكل احتياجات طفلك في مكان واحد',
    // From the store's categories, Kidia collection, branches and contact pages.
    ar: [
      'من أول طقم للبيبي لحد لبس الخروج واللعب، بنجمع لكم في كيديا ستور ملابس وأحذية وألعاب الأطفال في مكان واحد.',
      'هتلاقوا عندنا أطقم الولادة والسبوع، ومستلزمات الرضاعة والاستحمام والنوم، وكمان ملابس وشنط للبيبي من تشكيلة كيديا.',
      'ممكن تطلبوا من التطبيق أو الموقع ونوصّل لحد باب البيت، أو تزورونا في فروعنا في الإسكندرية وبرج العرب الجديدة ودمنهور والقاهرة.',
      'للسؤال عن منتج أو متابعة طلب، كلّمونا بالتليفون أو على واتساب. هتلاقوا عناوين الفروع وأرقامها في «فروعنا» في الإعدادات.',
    ],
    en: [
      'From your baby’s first outfit to clothes for playtime and days out, Kidia Store brings children’s clothing, shoes and toys together in one place.',
      'Explore newborn sets and essentials for feeding, bath time and sleep. Our Kidia collection also includes baby clothes and changing bags.',
      'Order through the app or website for home delivery, or visit us in Alexandria, New Borg El Arab, Damanhour or Cairo.',
      'Call or message us on WhatsApp for help with a product or order. You can find addresses and phone numbers under Our Branches in Settings.',
    ],
  ),
};

List<PrivacyBlock> localizedIntroduction(
  Uri source,
  String language,
  List<PrivacyBlock> published,
) {
  if (published.length != 1 || source.scheme != 'https') return published;
  final profile = _profiles[source.origin];
  if (profile == null) return published;
  final text = published.single.spans
      .map((s) => s.text)
      .join()
      .trim()
      .replaceAll(RegExp(r'\s+'), ' ');
  if (text != profile.tagline) return published;
  return directoryIntroduction(source, language);
}

// The web preview reads a public page index that has no footer text.
List<PrivacyBlock> directoryIntroduction(Uri source, String language) {
  final profile = _profiles[source.origin];
  if (profile == null) return const [];
  return [
    for (final paragraph in language == 'ar' ? profile.ar : profile.en)
      PrivacyBlock(
        type: PrivacyBlockType.paragraph,
        spans: [PrivacyTextSpan(text: paragraph)],
      ),
  ];
}
