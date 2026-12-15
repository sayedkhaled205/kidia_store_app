/// A chart carries its visible column names (including custom names), not
/// the editor's preset. Keep the table, diagram and legend on the same index.
enum Garment { tshirt, jacket, pants, romper, dress, fabric }

enum Measure {
  length('الطول', 'Length'),
  width('العرض', 'Width'),
  shoulders('عرض الكتف', 'Shoulder width'),
  chest('عرض الصدر', 'Chest width'),
  sleeve('طول الكم', 'Sleeve length'),
  total('الطول الكلي', 'Total length'),
  top('طول التيشيرت', 'T-shirt length'),
  pants('طول البنطلون', 'Pants length'),
  waist('عرض الخصر', 'Waist width'),
  around('محيط الوسط', 'Waist circumference'),
  rise('طول الحجر', 'Rise');

  const Measure(this.ar, this.en);
  final String ar, en;
  String label(bool arabic) => arabic ? ar : en;

  static final _labels = {
    for (final m in values) m.ar: m,
    for (final m in values) m.en.toLowerCase(): m,
    'عرض الكتفين': shoulders,
    'shoulders': shoulders,
    'عرض الوسط': waist,
    'محيط الخصر': around,
    'طول الحِجر': rise,
    'طول التي شيرت': top,
    'طول التي شرت': top,
    'طول التيشرت': top,
    't shirt length': top,
    'tshirt length': top,
    'shirt length': top,
    'trouser length': pants,
    'trousers length': pants,
    'طول البنطال': pants,
    'الطول الكلى': total,
    'full length': total,
    'front rise': rise,
  };

  static Measure? parse(String text) =>
      _labels[text
          .trim()
          .toLowerCase()
          .replaceFirst(RegExp(r'\s*\(\s*(?:cm|سم)\s*\)$'), '')
          .replaceAll(RegExp(r'\s+'), ' ')];

  String instruction(Garment garment, bool arabic) {
    final (a, e) = switch (this) {
      shoulders => (
        'من طرف الكتف إلى الطرف الآخر.',
        'From one shoulder seam to the other.',
      ),
      chest => (
        'من إبط إلى آخر عبر الصدر.',
        'Across the chest, under the arms.',
      ),
      sleeve => (
        'من خياطة الكتف حتى نهاية الكم.',
        'From the shoulder seam to the cuff.',
      ),
      waist => (
        'قِس عرض الخصر من طرف إلى آخر دون شدّ.',
        'Straight across the waist without stretching.',
      ),
      around => (
        'قِس عرض الوسط دون شدّ، ثم ضاعف الرقم.',
        'Measure across the relaxed waistband and double the width.',
      ),
      rise => (
        'من أعلى الوسط حتى ملتقى الساقين من الأمام.',
        'From the top of the front waistband to the crotch seam.',
      ),
      width => (
        'من الحافة إلى الحافة المقابلة أفقيًا.',
        'Straight across from edge to edge.',
      ),
      length || total || top || pants => switch (garment) {
        Garment.pants => (
          'من أعلى الوسط إلى نهاية الساق على الجانب.',
          'Along the outside from waistband to hem.',
        ),
        Garment.romper => (
          'من أعلى الكتف حتى نهاية القدم.',
          'From the top of the shoulder to the foot.',
        ),
        Garment.fabric => (
          'من أعلى القطعة إلى أسفلها.',
          'From the top edge to the bottom edge.',
        ),
        _ => (
          'من أعلى الكتف حتى أسفل القطعة.',
          'From the top of the shoulder to the bottom hem.',
        ),
      },
    };
    return arabic ? a : e;
  }
}

typedef GuideMark = ({int number, Measure measure});
typedef GarmentGuide = ({Garment garment, List<GuideMark> marks});

Garment? _namedGarment(String name) {
  final text = name.toLowerCase().replaceAll(RegExp('[ـ\u064B-\u0652]'), '');
  if (RegExp(
    'سالو?بي?ت|سلوبيت|أفرول|افرول|romper|onesie|sleepsuit|jumpsuit',
  ).hasMatch(text)) {
    return Garment.romper;
  }
  if (RegExp('جاكي?ت|jacket|coat').hasMatch(text)) return Garment.jacket;
  if (RegExp('فستان|فساتين|dress').hasMatch(text)) return Garment.dress;
  if (RegExp(
    'تي ?شي?رت|بلوز|قميص|سويت ?شي?رت|shirt|blouse|hoodie',
  ).hasMatch(text)) {
    return Garment.tshirt;
  }
  if (RegExp(
    'بنطلون|بنطال|بناطيل|سروال|pants|trousers|jeans|leggings',
  ).hasMatch(text)) {
    return Garment.pants;
  }
  return null;
}

List<GarmentGuide> garmentGuides(
  List<Measure?> columns,
  String name,
  String productType,
) {
  final marks = <GuideMark>[
    for (var i = 0; i < columns.length; i++)
      if (columns[i] case final Measure m) (number: i + 1, measure: m),
  ];
  final named = _namedGarment(name) ?? _namedGarment(productType);
  final upper = columns.any(
    const {
      Measure.chest,
      Measure.shoulders,
      Measure.sleeve,
      Measure.top,
    }.contains,
  );
  final lower =
      columns.contains(Measure.rise) || columns.contains(Measure.pants);
  final set =
      upper &&
      (lower ||
          ((columns.contains(Measure.waist) ||
                  columns.contains(Measure.around)) &&
              (columns.contains(Measure.top) ||
                  RegExp(
                    'طقم|بيجام|بجام|دفاي|outfit|two.piece|pajama',
                    caseSensitive: false,
                  ).hasMatch(name))));
  if (set) {
    bool forPants(GuideMark m) => const {
      Measure.pants,
      Measure.rise,
      Measure.waist,
      Measure.around,
    }.contains(m.measure);
    return [
      (
        garment: named == Garment.jacket ? Garment.jacket : Garment.tshirt,
        marks: marks.where((m) => !forPants(m)).toList(),
      ),
      (garment: Garment.pants, marks: marks.where(forPants).toList()),
    ];
  }
  // Chest and shoulder measurements cannot belong to trousers, even if
  // a product name also mentions trousers. Handle partially filled sets.
  final garment = switch (named) {
    _ when lower => Garment.pants,
    Garment.dress || Garment.romper || Garment.jacket => named!,
    _
        when upper &&
            !columns.contains(Measure.top) &&
            (columns.contains(Measure.waist) ||
                columns.contains(Measure.around)) &&
            named == null =>
      Garment.dress,
    _ when upper => Garment.tshirt,
    _
        when columns.contains(Measure.waist) ||
            columns.contains(Measure.around) =>
      Garment.pants,
    _ => named ?? Garment.fabric,
  };
  return [(garment: garment, marks: marks)];
}
