import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:pricetool/main.dart';

void main() {
  late Directory directory;
  late Box<Product> products;
  late DataBloc bloc;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('pricetool_product_test');
    Hive.init(directory.path);
    if (!Hive.isAdapterRegistered(3)) Hive.registerAdapter(CategoryAdapter());
    if (!Hive.isAdapterRegistered(2)) Hive.registerAdapter(ProductVariationAdapter());
    if (!Hive.isAdapterRegistered(0)) Hive.registerAdapter(ProductAdapter());
    if (!Hive.isAdapterRegistered(1)) Hive.registerAdapter(SettingsAdapter());
    if (!Hive.isAdapterRegistered(4)) Hive.registerAdapter(PrinterAdapter());
    if (!Hive.isAdapterRegistered(5)) Hive.registerAdapter(StorePresetAdapter());
    products = await Hive.openBox<Product>('products');
    final settings = await Hive.openBox<Settings>('settings');
    final categories = await Hive.openBox<Category>('categories');
    final printers = await Hive.openBox<Printer>('printers');
    final stores = await Hive.openBox<StorePreset>('stores');
    await categories.put('cat', Category(id: 'cat', name: 'Models'));
    await categories.put('other', Category(id: 'other', name: 'Other'));
    await products.put('product', Product(
      id: 'product',
      name: 'Original',
      categoryId: 'cat',
      smallVariation: ProductVariation(printTimeHours: 2, filamentGrams: 50),
      mediumVariation: ProductVariation(),
      largeVariation: ProductVariation(),
    ));
    bloc = DataBloc(products, settings, categories, printers, stores);
    final loaded = bloc.stream.first;
    bloc.add(LoadData());
    await loaded;
  });

  tearDown(() async {
    await bloc.close();
    await Hive.close();
    await directory.delete(recursive: true);
  });

  Future<void> openEditor(WidgetTester tester, {bool editing = true}) async {
    await tester.pumpWidget(BlocProvider.value(
      value: bloc,
      child: MaterialApp(
        home: Builder(builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => ProductDetailPage(
                product: editing ? products.get('product') : null,
              ),
            )),
            child: const Text('Open editor'),
          ),
        )),
      ),
    ));
    await tester.tap(find.text('Open editor'));
    await tester.pumpAndSettle();
  }

  Finder field(String label) => find.ancestor(
    of: find.text(label),
    matching: find.byType(TextFormField),
  );

  testWidgets('back prompts to cancel or discard only when changed', (tester) async {
    await openEditor(tester);
    await tester.enterText(field('Product Name'), 'Changed');
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Unsaved changes'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Changed'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(find.text('Open editor'), findsOneWidget);
    expect(products.get('product')!.name, 'Original');

    await tester.tap(find.text('Open editor'));
    await tester.pumpAndSettle();
    await tester.enterText(field('Product Name'), 'Changed');
    await tester.enterText(field('Product Name'), 'Original');
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Unsaved changes'), findsNothing);
    expect(find.text('Open editor'), findsOneWidget);
  });

  testWidgets('save on exit validates and persists changes', (tester) async {
    await openEditor(tester);
    await tester.enterText(field('Product Name'), '');
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('This field is required'), findsOneWidget);
    expect(find.text('Edit Product'), findsOneWidget);

    await tester.enterText(field('Product Name'), 'Saved name');
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    final saved = bloc.stream.firstWhere(
      (state) => state.products.any((product) => product.name == 'Saved name'),
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    await tester.runAsync(() => saved);
    await tester.pumpAndSettle();
    expect(find.text('Open editor'), findsOneWidget);
    expect(products.get('product')!.name, 'Saved name');
  });

  testWidgets('saved new products update instead of being duplicated', (tester) async {
    await openEditor(tester, editing: false);
    await tester.enterText(field('Product Name'), 'New product');
    await tester.ensureVisible(find.text('Calculate & Save'));
    final added = bloc.stream.firstWhere(
      (state) => state.products.any((product) => product.name == 'New product'),
    );
    await tester.tap(find.text('Calculate & Save'));
    await tester.pumpAndSettle();
    await tester.runAsync(() => added);
    await tester.pumpAndSettle();
    expect(products.length, 2);
    await tester.enterText(field('Product Name'), 'Updated product');
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    final updated = bloc.stream.firstWhere(
      (state) => state.products.any((product) => product.name == 'Updated product'),
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    await tester.runAsync(() => updated);
    await tester.pumpAndSettle();
    expect(products.length, 2);
    expect(products.values.where((product) => product.name == 'Updated product'), hasLength(1));
  });

  testWidgets('variation and switch changes are guarded after saving', (tester) async {
    await openEditor(tester);
    await tester.ensureVisible(find.text('Recalculate & Save'));
    final saved = bloc.stream.first;
    await tester.tap(find.text('Recalculate & Save'));
    await tester.pumpAndSettle();
    await tester.runAsync(() => saved);
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Open editor'), findsOneWidget);

    await tester.tap(find.text('Open editor'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Variations'));
    await tester.tap(find.text('Variations'));
    await tester.pumpAndSettle();
    await tester.enterText(field('Print Time (hours)').first, '3');
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Unsaved changes'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.enterText(field('Print Time (hours)').first, '2');
    await tester.ensureVisible(find.text('Run offsite ads'));
    await tester.tap(find.text('Run offsite ads'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Unsaved changes'), findsOneWidget);
  });

  testWidgets('changing category prompts before leaving', (tester) async {
    await openEditor(tester);
    await tester.tap(find.text('Models').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Other').last);
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Unsaved changes'), findsOneWidget);
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(products.get('product')!.categoryId, 'cat');
  });
}
