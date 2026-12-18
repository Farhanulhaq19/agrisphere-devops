import 'package:agrisphere/presentation/shared/i18n/app_lang.dart';

/// Common Pakistani crops, shared by quick sell, mandi rates and voice search.
/// [price] is a usual mandi price (Rs/kg) used when AgriSphere has no recent listings.
class Crop {
  final String key, name, urdu, category;
  final num price;
  final List<String> words; // what people type or say (English, Roman Urdu, Urdu)
  const Crop(this.key, this.name, this.urdu, this.category, this.price, this.words);
  String get photo => 'assets/photos/$key.jpg';
  String get label => AppLang.isUrdu ? urdu : name;
}

const kCrops = <Crop>[
  Crop('wheat', 'Wheat', 'گندم', 'Grains', 110, ['wheat', 'gandum', 'گندم', 'atta']),
  Crop('rice', 'Rice', 'چاول', 'Grains', 240, ['rice', 'basmati', 'chawal', 'چاول', 'دھان', 'paddy']),
  Crop('potato', 'Potato', 'آلو', 'Veggies', 55, ['potato', 'aloo', 'آلو']),
  Crop('onion', 'Onion', 'پیاز', 'Veggies', 70, ['onion', 'pyaz', 'پیاز']),
  Crop('tomato', 'Tomato', 'ٹماٹر', 'Veggies', 90, ['tomato', 'tamatar', 'ٹماٹر']),
  Crop('kinnow', 'Kinnow', 'کینو', 'Fruits', 130, ['kinnow', 'kinno', 'orange', 'کینو', 'کنو', 'مالٹا']),
  Crop('maize', 'Maize', 'مکئی', 'Grains', 65, ['maize', 'corn', 'makai', 'مکئی', 'مکی']),
  Crop('cotton', 'Cotton', 'کپاس', 'Grains', 200, ['cotton', 'phutti', 'kapas', 'کپاس', 'پھٹی']),
  Crop('chilli', 'Red Chilli', 'لال مرچ', 'Veggies', 400, ['chilli', 'chili', 'mirch', 'مرچ']),
  Crop('mango', 'Mango', 'آم', 'Fruits', 170, ['mango', 'aam', 'chaunsa', 'آم']),
];

Crop? cropFor(String text) {
  final t = text.toLowerCase();
  for (final c in kCrops) {
    if (c.words.any(t.contains)) return c;
  }
  return null;
}

/// Spoken Urdu words -> English search words, so "آلو" finds "Fresh Potatoes".
const _spoken = <String, String>{
  'ٹریکٹر': 'tractor', 'ہارویسٹر': 'harvester', 'کمبائن': 'harvester', 'تھریشر': 'thresher', 'سپرے': 'sprayer',
  'روٹاویٹر': 'rotavator', 'ڈرل': 'drill', 'ٹرالی': 'trolley', 'پمپ': 'pump', 'ٹیوب ویل': 'pump',
  'کھاد': 'fertilizer', 'یوریا': 'urea', 'ڈی اے پی': 'dap', 'بیج': 'seed', 'دوائی': 'spray',
  'گودام': 'warehouse', 'کولڈ سٹور': 'cold', 'کولڈ اسٹور': 'cold', 'سائلو': 'silo',
};

String spokenToSearch(String text) {
  final c = cropFor(text);
  if (c != null) return c.key == 'chilli' ? 'chilli' : c.name.toLowerCase();
  for (final e in _spoken.entries) {
    if (text.contains(e.key)) return e.value;
  }
  return text;
}

/// "پانچ سو" / "500" / "۵۰۰" / "five hundred" / "10 من" -> number. Maund (من) = 40 kg.
num? parseSpokenNumber(String text) {
  var t = text.trim().toLowerCase();
  const urduDigits = '۰۱۲۳۴۵۶۷۸۹';
  for (var i = 0; i < 10; i++) {
    t = t.replaceAll(urduDigits[i], '$i').replaceAll('٠١٢٣٤٥٦٧٨٩'[i], '$i');
  }
  t = t.replaceAll(',', '');
  final maund = t.contains('من') || t.contains('maund') || t.contains('mun');
  const words = <String, num>{
    'آدھا': 0.5, 'ڈیڑھ': 1.5, 'ڈھائی': 2.5,
    'ایک': 1, 'دو': 2, 'تین': 3, 'چار': 4, 'پانچ': 5, 'چھ': 6, 'سات': 7, 'آٹھ': 8, 'نو': 9, 'دس': 10,
    'گیارہ': 11, 'بارہ': 12, 'پندرہ': 15, 'بیس': 20, 'پچیس': 25, 'تیس': 30, 'چالیس': 40, 'پچاس': 50,
    'ساٹھ': 60, 'ستر': 70, 'اسی': 80, 'نوے': 90,
    'one': 1, 'two': 2, 'three': 3, 'four': 4, 'five': 5, 'six': 6, 'seven': 7, 'eight': 8, 'nine': 9, 'ten': 10,
    'twenty': 20, 'thirty': 30, 'forty': 40, 'fifty': 50, 'sixty': 60, 'seventy': 70, 'eighty': 80, 'ninety': 90,
  };
  num total = 0, cur = 0;
  var found = false;
  for (final w in t.split(RegExp(r'\s+'))) {
    final d = num.tryParse(w.replaceAll(RegExp(r'[^0-9.]'), ''));
    if (RegExp(r'\d').hasMatch(w) && d != null) {
      cur += d;
      found = true;
    } else if (words.containsKey(w)) {
      cur += words[w]!;
      found = true;
    } else if (w == 'سو' || w == 'hundred') {
      cur = (cur == 0 ? 1 : cur) * 100;
      found = true;
    } else if (w == 'ہزار' || w == 'thousand') {
      total += (cur == 0 ? 1 : cur) * 1000;
      cur = 0;
      found = true;
    } else if (w == 'لاکھ' || w == 'lakh' || w == 'lac') {
      total += (cur == 0 ? 1 : cur) * 100000;
      cur = 0;
      found = true;
    }
  }
  if (!found) return null;
  final n = total + cur;
  return maund ? n * 40 : n;
}
