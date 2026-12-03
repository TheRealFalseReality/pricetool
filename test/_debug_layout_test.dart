import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:pricetool/main.dart';

void main() {
  testWidgets('wide product grid and pricing overview remain usable', (tester) async {
    final directory = await Directory.systemTemp.createTemp('pricetool_test');
    Hive.init(directory.path);
    Hive.registerAdapter(CategoryAdapter());
    Hive.registerAdapter(ProductVariationAdapter());
    Hive.registerAdapter(ProductAdapter());
    Hive.registerAdapter(SettingsAdapter());
    Hive.registerAdapter(PrinterAdapter());
    Hive.registerAdapter(StorePresetAdapter());

    final products = await Hive.openBox<Product>('products');
    final settings = await Hive.openBox<Settings>('settings');
    final categories = await Hive.openBox<Category>('categories');
    final printers = await Hive.openBox<Printer>('printers');
    final stores = await Hive.openBox<StorePreset>('stores');
    final category = Category(id: 'cat', name: 'Models', smallPriceCap: 1);
    await categories.put(category.id, category);
    await stores.put('other', StorePreset(id: 'other', name: 'Other'));
    for (var i = 0; i < 8; i++) {
      await products.put('$i', Product(
        id: '$i',
        name: 'Product $i',
        categoryId: category.id,
        smallVariation: ProductVariation(printTimeHours: 2, filamentGrams: 100),
        mediumVariation: ProductVariation(),
        largeVariation: ProductVariation(),
        listingUrl: 'https://example.com',
      ));
    }

    final bloc = DataBloc(products, settings, categories, printers, stores);
    final loaded = bloc.stream.first;
    bloc.add(LoadData());
    await loaded;
    addTearDown(() async {
      await bloc.close();
      await Hive.close();
      await directory.delete(recursive: true);
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    tester.view.devicePixelRatio = 1;
    for (final width in [1080.0, 1400.0, 1920.0]) {
      tester.view.physicalSize = Size(width, 900);
      await tester.pumpWidget(BlocProvider.value(
        value: bloc,
        child: const MaterialApp(home: HomePage()),
      ));
      await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 20));
      expect(tester.takeException(), isNull);
      expect(tester.getTopLeft(find.text('Product 0')).dy,
          tester.getTopLeft(find.text('Product 3')).dy);
    }

    await tester.tap(find.text('Product 0'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 20));
    expect(find.text('Price overview'), findsOneWidget);
    expect(find.text('Etsy: \$1.00'), findsOneWidget);
    expect(find.text('Other: \$1.00'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Price overview')).dx,
        lessThan(tester.getTopLeft(find.text('Product Information')).dx));

    await tester.tap(find.text('Small'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 20));
    expect(find.text('Small · Pricing breakdown'), findsOneWidget);
    expect(find.textContaining('Store fees:'), findsWidgets);
    expect(find.textContaining('Net profit:'), findsWidgets);
    expect(find.textContaining('Chart shows positive amounts only'), findsWidgets);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 20));
    await tester.ensureVisible(find.text('Variations'));
    await tester.tap(find.text('Variations'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 20));
    final hours = find.ancestor(
      of: find.text('Print Time (hours)'),
      matching: find.byType(TextFormField),
    );
    await tester.ensureVisible(hours.first);
    await tester.enterText(hours.first, '0');
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 20));
    expect(find.text('Price overview'), findsNothing);
    await tester.enterText(hours.first, '2');
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 20));
    expect(find.text('Etsy: \$1.00'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

