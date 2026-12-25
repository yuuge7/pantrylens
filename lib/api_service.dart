import 'dart:convert';
import 'package:http/http.dart' as http;
import 'services/error_reporter.dart';

class ApiService {
  ApiService({http.Client? client}) : _client = client;
  final http.Client? _client;
  static const hosts = [
    'world.openfoodfacts.org',
    'world.openproductsfacts.org',
  ];

  /// Retail barcodes only. The camera also reads QR codes, whose contents
  /// (Wi-Fi passwords, private links) must never leave the device.
  static final _retailBarcode = RegExp(r'^\d{1,14}$');

  static String _category(String categories) {
    bool has(String words) => RegExp('\\b(?:$words)').hasMatch(categories);
    if (has('dair|milk|yogurt|yoghurt')) return 'Dairy';
    if (has('vegetable|fruit')) return 'Produce';
    if (has('meat|fish')) return 'Meat & fish';
    if (has('beverage|drink')) return 'Drinks';
    if (has(r'baby\b|babies')) return 'Baby';
    // Whole words: "petit-dejeuners" (breakfasts) is not pet food.
    if (has(r'pets?\b|petfood')) return 'Pet';
    if (has('clean')) return 'Cleaning';
    return 'Other';
  }

  Future<Map<String, String?>> fetchProductByBarcode(String barcode) async {
    if (!_retailBarcode.hasMatch(barcode)) {
      return {'product_name': null, 'image_url': null};
    }
    for (final host in hosts) {
      try {
        final uri = Uri.https(host, '/api/v2/product/$barcode.json');
        const headers = {'User-Agent': 'PantryLens/1.0 (Flutter app)'};
        final response = await (_client?.get(uri, headers: headers) ??
                http.get(uri, headers: headers))
            .timeout(const Duration(seconds: 6));
        if (response.statusCode != 200) continue;
        final decoded = jsonDecode(response.body);
        if (decoded is! Map || decoded['product'] is! Map) continue;
        final p = decoded['product'] as Map;
        String? str(Object? v) =>
            v is String && v.trim().isNotEmpty ? v.trim() : null;
        final categories =
            '${p['categories'] ?? ''} ${p['categories_tags'] ?? ''}'.toLowerCase()
            // Umbrella tag on nearly every dry food; says nothing about drinks.
            .replaceAll(RegExp(r'foods[ -]and[ -]beverages'), '');
        final nutrients = p['nutriments'];
        final nutrition =
            nutrients is Map
                ? [
                  for (final (key, label) in [
                    ('energy-kcal_100g', 'kcal'),
                    ('fat_100g', 'g fat'),
                    ('carbohydrates_100g', 'g carbs'),
                    ('proteins_100g', 'g protein'),
                    ('salt_100g', 'g salt'),
                  ])
                    if (nutrients[key] is num) '${nutrients[key]} $label',
                ].join(' · ')
                : '';
        return {
          'product_name':
              str(p['product_name']) ??
              str(p['product_name_en']) ??
              str(p['generic_name']),
          'image_url': str(p['image_url']) ?? str(p['image_front_url']),
          'category': _category(categories),
          'ingredients': str(p['ingredients_text']) ?? '',
          'allergens':
              (p['allergens_tags'] is List
                  ? (p['allergens_tags'] as List)
                      .map((a) => '$a'.split(':').last)
                      .join(',')
                  : str(p['allergens'])) ??
              '',
          'nutrition': nutrition,
        };
      } catch (e, s) {
        await ErrorReporter.capture(e, s);
      }
    }
    return {'product_name': null, 'image_url': null};
  }
}
