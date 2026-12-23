import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lookup_app/models/deal.dart';
import 'package:lookup_app/theme/app_theme.dart';
import 'package:lookup_app/widgets/deal_card.dart';

void main() {
  testWidgets('DealCard shows price and discount', (tester) async {
    final deal = Deal(
      id: 'd1',
      watcherId: 'w1',
      watcherQuery: 'AirPods',
      storeId: 'amazon',
      storeName: 'Amazon',
      storeDomain: 'amazon.com',
      title: 'AirPods Bundle',
      url: 'https://www.amazon.com',
      imageUrl: '',
      currentPrice: 99,
      originalPrice: 149,
      discountPercent: 34,
      score: 80,
      isBest: true,
      foundAt: DateTime.utc(2026, 8, 24),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: buildLookupTheme(),
        home: Scaffold(body: DealCard(deal: deal)),
      ),
    );

    expect(find.text('AirPods Bundle'), findsOneWidget);
    expect(find.text('BEST'), findsOneWidget);
    expect(find.text('34% off'), findsOneWidget);
    expect(find.text('SANDBOX'), findsNothing);
    expect(find.text('PRODUCTION'), findsNothing);
  });

  testWidgets('DealCard shows empty store row with criteria', (tester) async {
    final deal = Deal(
      id: 'd-empty',
      watcherId: 'w1',
      watcherQuery: 'AirPods',
      storeId: 'ebay',
      storeName: 'eBay',
      storeDomain: 'ebay.com',
      title: 'No listings from eBay',
      url: 'https://www.ebay.com',
      imageUrl: '',
      currentPrice: 0,
      originalPrice: 0,
      discountPercent: 0,
      score: -100,
      isBest: false,
      isEmpty: true,
      emptyReason: 'eBay returned no listings in sandbox.',
      ebayEnv: 'sandbox',
      maxPrice: 150,
      minDiscountPercent: 15,
      foundAt: DateTime.utc(2026, 8, 24),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: buildLookupTheme(),
        home: Scaffold(body: DealCard(deal: deal)),
      ),
    );

    expect(find.text('No listings'), findsOneWidget);
    expect(find.text('eBay returned no listings in sandbox.'), findsOneWidget);
    expect(find.text('SANDBOX'), findsOneWidget);
    expect(find.text('PRODUCTION'), findsNothing);
    expect(find.text('Item: "AirPods" · Max \$150 · Min 15% off'), findsOneWidget);
    expect(find.text('34% off'), findsNothing);
  });

  testWidgets('DealCard hides PRODUCTION badge on live eBay listings', (tester) async {
    final deal = Deal(
      id: 'd-ebay',
      watcherId: 'w1',
      watcherQuery: 'AirPods',
      storeId: 'ebay',
      storeName: 'eBay',
      storeDomain: 'ebay.com',
      title: 'AirPods Pro',
      url: 'https://www.ebay.com',
      imageUrl: '',
      currentPrice: 99,
      originalPrice: 149,
      discountPercent: 34,
      score: 80,
      isBest: false,
      ebayEnv: 'production',
      condition: 'Used',
      shippingLabel: 'Free shipping',
      bestOffer: true,
      foundAt: DateTime.utc(2026, 8, 24),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: buildLookupTheme(),
        home: Scaffold(body: DealCard(deal: deal)),
      ),
    );

    expect(find.text('AirPods Pro'), findsOneWidget);
    expect(find.text('PRODUCTION'), findsNothing);
    expect(find.text('SANDBOX'), findsNothing);
    expect(find.text('Used'), findsOneWidget);
    expect(find.text('Best Offer'), findsOneWidget);
    expect(find.text('Free shipping'), findsOneWidget);
  });

  testWidgets('DealCard shows the age of old Google Shopping prices only', (tester) async {
    Future<void> show(String storeId, Duration age) => tester.pumpWidget(
          MaterialApp(
            theme: buildLookupTheme(),
            home: Scaffold(
              body: DealCard(
                deal: Deal(
                  id: 'd1',
                  watcherId: 'w1',
                  watcherQuery: 'range',
                  storeId: storeId,
                  storeName: 'Walmart',
                  storeDomain: '',
                  title: 'Range',
                  url: '',
                  imageUrl: '',
                  currentPrice: 500,
                  originalPrice: 700,
                  discountPercent: 29,
                  score: 50,
                  isBest: false,
                  foundAt: DateTime.now().toUtc().subtract(age),
                ),
              ),
            ),
          ),
        );

    await show(googleShoppingStoreId, const Duration(days: 3, hours: 1));
    expect(find.text('WALMART · Checked 3 days ago'), findsOneWidget);
    await show(googleShoppingStoreId, const Duration(hours: 13));
    expect(find.text('WALMART'), findsOneWidget);
    await show('ebay', const Duration(days: 3));
    expect(find.text('WALMART'), findsOneWidget);
  });

  testWidgets('DealCard shows freight instead of a huge shipping price', (tester) async {
    final deal = Deal(
      id: 'd-freight',
      watcherId: 'w1',
      watcherQuery: 'electric range',
      storeId: 'ebay',
      storeName: 'eBay',
      storeDomain: 'ebay.com',
      title: 'GE 500 Series GRF500PVBB',
      url: 'https://www.ebay.com',
      imageUrl: '',
      currentPrice: 297,
      originalPrice: 549,
      discountPercent: 46,
      score: 80,
      isBest: false,
      shippingLabel: '\$799.00 shipping',
      foundAt: DateTime.utc(2026, 8, 24),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: buildLookupTheme(),
        home: Scaffold(body: DealCard(deal: deal)),
      ),
    );

    expect(find.text('Freight shipping'), findsOneWidget);
    expect(find.textContaining('799'), findsNothing);
  });

  testWidgets('DealPhotoGallery tap shows that image in the hero', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildLookupTheme(),
        home: const Scaffold(
          body: SingleChildScrollView(
            child: DealPhotoGallery(
              images: [
                'https://example.com/main.jpg',
                'https://example.com/extra.jpg',
              ],
              storeName: 'eBay',
              storeId: 'ebay',
            ),
          ),
        ),
      ),
    );

    Image heroImage() {
      return tester.widget<Image>(
        find.descendant(
          of: find.byKey(const ValueKey('deal-hero')),
          matching: find.byType(Image),
        ),
      );
    }

    expect((heroImage().image as NetworkImage).url, 'https://example.com/main.jpg');
    final thumb = find.byKey(const ValueKey('deal-thumb-1'));
    await tester.ensureVisible(thumb);
    await tester.tap(thumb);
    await tester.pump();
    expect((heroImage().image as NetworkImage).url, 'https://example.com/extra.jpg');
  });

  testWidgets('theme keeps Material icon data on Icon widgets', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildLookupTheme(),
        home: const Scaffold(
          body: Icon(Icons.home_outlined),
          floatingActionButton: FloatingActionButton(
            onPressed: null,
            child: Icon(Icons.add),
          ),
        ),
      ),
    );

    expect(find.byIcon(Icons.home_outlined), findsOneWidget);
    expect(find.byIcon(Icons.add), findsOneWidget);
  });
}
