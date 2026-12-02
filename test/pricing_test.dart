import 'package:flutter_test/flutter_test.dart';
import 'package:pricetool/main.dart';

Product _product({
  required double hours,
  required double grams,
  bool ads = true,
  double passThrough = 100,
}) {
  return Product(
    id: 'p1',
    name: 'Test',
    categoryId: 'cat',
    smallVariation: ProductVariation(printTimeHours: hours, filamentGrams: grams),
    mediumVariation: ProductVariation(),
    largeVariation: ProductVariation(),
    runOffsiteAds: ads,
    shippingPassThroughPct: passThrough,
  );
}

Category _category({double shipping = 2}) => Category(
      id: 'cat',
      name: 'Test',
      shippingCost: shipping,
    );

StorePriceQuote _etsyQuote({
  required double hours,
  required double grams,
  bool ads = true,
  double passThrough = 100,
  StorePreset? store,
  double shipping = 2,
}) {
  final preset = store ?? StorePreset.etsy();
  final solve = solveVariation(
    hours: hours,
    grams: grams,
    category: _category(shipping: shipping),
    settings: Settings.defaults(),
    printers: Printer.defaultFleet(),
    stores: [preset],
    runOffsiteAds: ads,
    shippingPassThroughPct: passThrough,
  );
  return solve.stores.single;
}

void main() {
  test('print time splits total hours into days and remainder hours', () {
    final variation = ProductVariation(printTimeHours: 34);
    expect(variation.printDays, 1);
    expect(variation.printRemainderHours, 10);
    expect(formatPrintTime(34), '1 d 10 h');
  });

  test('below the free-shipping threshold does not bake shipping into price or cost', () {
    final quote = _etsyQuote(hours: 1, grams: 50);
    final withoutShippingEstimate = _etsyQuote(hours: 1, grams: 50, shipping: 0);
    expect(quote.finalPrice, lessThan(35));
    expect(quote.shippingAbsorbed, isFalse);
    expect(quote.absorbedShipping, 0);
    expect(quote.finalPrice, withoutShippingEstimate.finalPrice);
    expect(quote.finalCost, closeTo(withoutShippingEstimate.finalCost, 0.001));

    final priced = computeProductPricing(
      _product(hours: 1, grams: 50),
      _category(),
      Settings.defaults(),
      Printer.defaultFleet(),
      [StorePreset.etsy()],
    );
    expect(priced.smallVariation.etsyPrice, quote.finalPrice);
    expect(priced.smallVariation.profit, closeTo(quote.netProfit, 0.001));
    expect(priced.smallVariation.costsByStore![StorePreset.etsyId], closeTo(quote.finalCost, 0.001));
  });

  test('at or above \$35 with 100% pass-through bakes category shipping into the item', () {
    final quote = _etsyQuote(hours: 20, grams: 800);
    final withoutShippingEstimate = _etsyQuote(hours: 20, grams: 800, shipping: 0);
    expect(quote.finalPrice, greaterThanOrEqualTo(35));
    expect(quote.shippingAbsorbed, isTrue);
    expect(quote.absorbedShipping, 2);
    expect(quote.finalCost, greaterThan(withoutShippingEstimate.finalCost));
    expect(quote.finalPrice, greaterThan(withoutShippingEstimate.finalPrice));
  });

  test('baked-in shipping covers its fees without adding profit', () {
    final store = StorePreset.etsy()..priceRounding = StorePreset.roundNone;
    final withoutShipping = _etsyQuote(hours: 20, grams: 800, shipping: 0, store: store);
    final half = _etsyQuote(hours: 20, grams: 800, shipping: 10, passThrough: 50, store: store);
    final full = _etsyQuote(hours: 20, grams: 800, shipping: 10, store: store);

    for (final quote in [half, full]) {
      final shippingCharge = quote.absorbedShipping * 1.03 / (1 - 0.125);
      expect(quote.shippingAbsorbed, isTrue);
      expect(quote.finalPrice - withoutShipping.finalPrice, closeTo(shippingCharge, 0.01));
      expect(quote.netProfit, closeTo(withoutShipping.netProfit, 0.01));
      expect(quote.variableFees, closeTo(quote.finalPrice * 0.125, 0.0001));
      expect(quote.returnAllowance - withoutShipping.returnAllowance,
          closeTo(quote.absorbedShipping * 0.03, 0.0001));
    }
    expect(half.absorbedShipping, 5);
    expect(full.absorbedShipping, 10);

    final priced = computeProductPricing(
      _product(hours: 20, grams: 800),
      _category(shipping: 10),
      Settings.defaults(),
      Printer.defaultFleet(),
      [store],
    );
    expect(priced.smallVariation.etsyPrice, full.finalPrice);
    expect(priced.smallVariation.profit, closeTo(full.netProfit, 0.0001));
  });

  test('profit is the category share of the final price', () {
    final quote = _etsyQuote(hours: 1, grams: 50);
    final share = quote.netProfit / quote.finalPrice;
    expect(share, greaterThanOrEqualTo(0.5));
    expect(share, lessThan(0.6));
  });

  test('.99 rounding ends the final price at .99', () {
    final store = StorePreset.etsy()..priceRounding = StorePreset.roundEndNine;
    final quote = _etsyQuote(hours: 20, grams: 800, store: store);
    expect(quote.finalPrice - quote.finalPrice.floorToDouble(), closeTo(0.99, 0.001));
  });

  test('labor is hourly wage times category minutes, and scales with the wage', () {
    final category = _category()..laborMinutes = 15;
    final base = quoteProductCost(
      hours: 1,
      grams: 50,
      category: category,
      settings: Settings.defaults(),
      printers: Printer.defaultFleet(),
    );
    expect(base.laborCost, closeTo(6.5, 0.001));
    final raised = Settings.defaults()..hourlyWage = 52;
    final doubled = quoteProductCost(
      hours: 1,
      grams: 50,
      category: category,
      settings: raised,
      printers: Printer.defaultFleet(),
    );
    expect(doubled.laborCost, closeTo(13, 0.001));
  });

  test('ads off excludes the offsite ads percent from variable fees', () {
    final withAds = _etsyQuote(hours: 20, grams: 800, ads: true);
    final withoutAds = _etsyQuote(hours: 20, grams: 800, ads: false);
    expect(withAds.variableFees, closeTo(withAds.finalPrice * 0.125, 0.02));
    expect(withoutAds.variableFees, closeTo(withoutAds.finalPrice * 0.095, 0.02));
    expect(withoutAds.variableFees, isNot(closeTo(withoutAds.finalPrice * 0.125, 0.05)));
  });

  test('shipping transaction percent is not charged when shipping is inside the item price', () {
    final normal = _etsyQuote(hours: 20, grams: 800);
    final noShipFee = _etsyQuote(
      hours: 20,
      grams: 800,
      store: StorePreset.etsy()..shipTxPct = 0,
    );
    expect(noShipFee.finalPrice, normal.finalPrice);
    expect(noShipFee.finalCost, closeTo(normal.finalCost, 0.001));
  });

  test('pass-through percent scales the shipping baked into the item', () {
    final full = _etsyQuote(hours: 20, grams: 800);
    final half = _etsyQuote(hours: 20, grams: 800, passThrough: 50);
    expect(full.shippingAbsorbed, isTrue);
    expect(half.shippingAbsorbed, isTrue);
    expect(half.absorbedShipping, closeTo(1, 0.001));
    expect(half.finalCost, lessThan(full.finalCost));
    expect(half.finalPrice, lessThanOrEqualTo(full.finalPrice));
  });

  test('free shipping off leaves shipping out even when the price is above the threshold', () {
    final quote = _etsyQuote(
      hours: 20,
      grams: 800,
      store: StorePreset.etsy()..freeShippingEnabled = false,
    );
    expect(quote.finalPrice, greaterThanOrEqualTo(35));
    expect(quote.shippingAbsorbed, isFalse);
    expect(quote.absorbedShipping, 0);
  });
}
