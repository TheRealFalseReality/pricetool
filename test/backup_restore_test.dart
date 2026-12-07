import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:pricetool/main.dart';

void main() {
  test('backup is readable JSON and contains every persisted data group', () {
    final settings = Settings.defaults()..hourlyWage = 32;
    final category = Category(
      id: 'cat',
      name: 'Models',
      filamentCostPerKg: 21,
      shippingCost: 4,
      profitMargin: 45,
      licensePerYear: 200,
      licenseUnitsPerYear: 75,
      laborMinutes: 20,
      reprintBufferPct: 5,
      smallPriceCap: 30,
      multicolorSmallPriceCap: 35,
      multicolorSmallPriceMin: 25,
      variationSizeNames: ['Mini', 'Maxi'],
    );
    final variation = ProductVariation(
      printTimeHours: 28,
      filamentGrams: 80,
      etsyPrice: 42,
      profit: 14,
      originalPrice: 39,
      numberOfModels: 2,
      pricesByStore: {'etsy': 42, 'shopify': 43},
      costsByStore: {'etsy': 28, 'shopify': 29},
    );
    final product = Product(
      id: 'product',
      name: 'Test model',
      categoryId: 'cat',
      smallVariation: variation,
      mediumVariation: ProductVariation(),
      largeVariation: ProductVariation(),
      imageUrl: 'https://example.com/image.png',
      listingUrl: 'https://example.com/listing',
      totalSales: 7,
      totalRevenue: 123.45,
      smallMulticolorVariation: ProductVariation(numberOfModels: 3),
      additionalVariations: [ProductVariation(printTimeHours: 12)],
      additionalVariationNames: ['Custom'],
      runOffsiteAds: false,
      shippingPassThroughPct: 80,
    );
    final printer = Printer(
      id: 'printer',
      name: 'Test printer',
      watts: 300,
      wearPerHour: 0.4,
    );
    final store = StorePreset.etsy()
      ..listingFee = 0.3
      ..freeShippingBakeIn = 8
      ..priceRounding = StorePreset.roundNone;
    final state = DataState(
      products: [product],
      settings: settings,
      categories: [category],
      printers: [printer],
      storePresets: [store],
    );

    final encoded = encodeBackupData(state);
    final decoded = jsonDecode(encoded) as Map<String, dynamic>;

    expect(encoded, contains('\n'));
    expect(decoded['settings'], settings.toJson());
    expect(decoded['categories'], [category.toJson()]);
    expect(decoded['products'], [product.toJson()]);
    expect(decoded['printers'], [printer.toJson()]);
    expect(decoded['storePresets'], [store.toJson()]);
    expect((decoded['products'] as List).single['totalSales'], 7);
    expect((decoded['products'] as List).single['totalRevenue'], 123.45);
  });
}
