import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pricetool/main.dart';

void main() {
  testWidgets('product images use the web fallback for cross-origin URLs', (tester) async {
    const url = 'https://i.etsystatic.com/example.jpg';
    await tester.pumpWidget(
      const MaterialApp(home: ProductImage(url: '  $url  ')),
    );

    final image = tester.widget<Image>(find.byType(Image));
    final provider = image.image as NetworkImage;
    expect(provider.url, url);
    expect(provider.webHtmlElementStrategy, WebHtmlElementStrategy.fallback);
  });

  testWidgets('invalid image URLs show the placeholder', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: ProductImage(url: 'not a URL')),
    );

    expect(find.byType(Image), findsNothing);
    expect(find.byIcon(Icons.widgets_outlined), findsOneWidget);
  });

  testWidgets('failed image loads show the placeholder', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: ProductImage(url: 'https://example.com/missing.jpg')),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.widgets_outlined), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
