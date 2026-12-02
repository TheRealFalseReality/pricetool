# Copilot Instructions for pricetool

## Project Overview

**pricetool** is a Flutter web application that calculates optimal pricing for 3D-printed products. Each product belongs to a category and has its own variations. Cost is layered: machine cost, then product cost, then store-preset costs. The result is a final price and a final cost per store. Lists show the Etsy store's final price and net profit. The app also provides a statistics dashboard and sales tracking with CSV import from Etsy order history.

The app is deployed as a static web site to GitHub Pages via the `.github/workflows/deploy.yml` workflow.

## Repository Structure

```
lib/
  main.dart          # Entire application in one file
web/
  index.html         # Flutter web entry point
  manifest.json
pubspec.yaml         # Project manifest and dependencies
analysis_options.yaml # Dart linting configuration
.github/
  workflows/
    deploy.yml       # GitHub Actions: build Flutter web + deploy to GitHub Pages
```

## Tech Stack

- **Language**: Dart (SDK `^3.9.2`)
- **Framework**: Flutter (stable channel, `3.x` in CI)
- **State Management**: `flutter_bloc` (BLoC pattern with `DataBloc`)
- **Local Storage**: `hive` + `hive_flutter` (typed boxes with manual adapters)
- **Packages**: `url_launcher`, `uuid`, `intl`, `file_picker`, `file_saver`, `cupertino_icons`
- **Linting**: `flutter_lints`
- **Design**: Material 3 dark theme built by `_buildDarkTheme()` (teal accent `kAccentColor` `#00BFA5`, surfaces `kBgColor` / `kSurfaceColor`). Desktop-first: `PageContainer` caps content width, and `MainNavigationPage` uses a `NavigationRail` at 900px+ wide and a `NavigationBar` below that. Use `ProductImage` for any product image URL.

## Architecture: Single-File Design

All application code lives in `lib/main.dart`. The file is structured in clearly labeled sections:

1. **Part 1 – Data Models** (HiveObjects): `Category`, `ProductVariation`, `Product`, `Settings`, `Printer`, `StorePreset`
2. **Part 2 – Hive Type Adapters**: Manual adapters (`CategoryAdapter`, `ProductAdapter`, `PrinterAdapter`, `StorePresetAdapter`, etc.)
3. **Part 3 – State Management (BLoC)**: `DataEvent` subclasses, `DataState`, `DataBloc`
4. **Part 3.5 – Pricing**: `quoteProductCost`, `solveVariation`, `computeProductPricing`
5. **UI – Pages and Widgets**: `MyApp`, `MainNavigationPage`, `HomePage`, `StatisticsPage`, `SettingsPage`, `CategoryEditPage`, `ProductDetailPage`, and helper widgets

When adding new features, follow this same file layout. Do **not** split code into multiple files unless the single-file constraint is explicitly relaxed.

## Data Models

### `Product` (HiveType 0)
- `id`, `name`, `imageUrl`, `listingUrl`, `categoryId`
- `smallVariation`, `mediumVariation`, `largeVariation` (required `ProductVariation`; legacy copies of the first variations)
- `smallMulticolorVariation`, `mediumMulticolorVariation`, `largeMulticolorVariation` (optional)
- `additionalVariations` / `additionalVariationNames` (category-defined variations; preferred over legacy sizes)
- `totalSales` (int, default 0), `totalRevenue` (double, default 0.0)
- `runOffsiteAds` (bool, default true), `shippingPassThroughPct` (double, default 100)

### `ProductVariation` (HiveType 2)
- `printTimeHours` (total hours; UI enters days + hours), `filamentGrams`, `etsyPrice`, `profit`, `originalPrice`
- `numberOfModels` (int, multicolor batch pricing, default 1)
- `pricesByStore` / `costsByStore` (final price and final cost per store preset)

### `Category` (HiveType 3)
Per-category product-cost settings: `filamentCostPerKg` (default 17.50), `laborMinutes` (default 15, priced at the global hourly wage), `licensePerYear` (default $150) ÷ `licenseUnitsPerYear` (default 50 models sold) = license per model, `reprintBufferPct` (default 4), `shippingCost` (2.00, estimate only), `profitMargin` (default 50, the profit as a percent of the final price, 0–80). Advanced fields: first-variation price cap and the multicolor cap and minimum. `variationSizeNames` is the ordered variation list. Do not rename that Hive field. Avoidance zones and variation gaps were removed; their Hive field ids (7–12) are no longer read or written.

### `Settings` (HiveType 1)
Pricing uses `electricityCostKwh` (0.15) and `hourlyWage` (26, Hive field 5). Legacy Hive fields 1–4 (`etsyFeesPercent`, `etsyListingFee`, `averagePowerWatts`, `reprintBufferPct`) are no longer read or written.

### `Printer` (HiveType 4)
`id`, `name`, `watts`, `wearPerHour` (default 0.35). Seed fleet: Qidi Q2 260W, Qidi Max4 #1 350W, Qidi Max4 #2 350W, Ender 3 Pro (Sprite) 145W. Pricing uses the fleet average. At least one printer must remain. No per-product printer picker.

### `StorePreset` (HiveType 5)
Seed id `etsy`, name `Etsy`: listing $0.20, item transaction 6.5%, shipping transaction 6.5% (saved, not charged again when shipping is inside the item price), payment 3% + $0.25, offsite ads 3%, Etsy Plus on at $10/mo and 3 orders/day, free shipping on at $35, return allowance 3%, `priceRounding` `evenDollar` (even whole dollars). Other options: `endNine` (x.99), `endZero` (any whole dollar), `none` (cents). Do not delete the Etsy preset or the last store. Adding another store stores and shows its price and cost on the product breakdown.

## Pricing

Machine cost → product cost → store costs = final cost. Also return a final price per store.

- Machine cost = power (hours × average watts / 1000 × $/kWh) + wear (hours × average wear).
- Labor = hourly wage × category labor minutes / 60. License share = category license per year ÷ models per year.
- Product cost = machine cost + filament + labor + license share + reprint buffer. Reprint = (filament + power + wear) × category reprint %.
- Store cost = listing + payment fixed + Etsy Plus per order (if enabled) + variable fees on the posted price (item transaction + payment % + ads % if the product toggle is on) + return allowance + absorbed shipping. Return allowance = (product cost + absorbed shipping) × return %.
- Profit is a share of the final price: `profitMargin` = net profit ÷ final price. The price is solved in closed form: P × (1 − v − m) = (C + S) × (1 + r) + F, where v is the variable fee rate, m the profit share, C product cost, S absorbed shipping, r return rate, and F fixed per-sale fees. The denominator is floored at 0.05.
- Absorbed shipping only when that store's free-shipping toggle is on and the pre-shipping price is at or above the threshold: category shipping × product pass-through %. Below the threshold, or if free shipping is off, shipping is not in the item price or the final cost.
- Final price = the store's rounding mode, then per-store cap rules. Variable fees are recomputed from the posted price.
- `etsyPrice` / `profit` store the Etsy final price and net profit (final price − final cost).
- Print time UI is days + hours. Total hours = days × 24 + hours, stored in `printTimeHours`.
- One shared quote (`computeProductPricing`) is used by product save, recalculate-all, and settings/category/fleet/store updates. Do not duplicate the fee math in a page.
- `buildVariationQuoteText` produces the plain-text quote; the product page copies one variation or the whole product.

## BLoC Events

```dart
LoadData, AddProduct, UpdateProduct, DeleteProduct,
UpdateSettings, AddCategory, UpdateCategory, DeleteCategory,
RestoreData, IncrementSales, RecalculateAllPrices,
SavePrinters, SaveStorePresets, SaveGlobalPricing
```

State: `DataState(products, settings, categories, printers, storePresets)`

Changing settings, categories, printers, or store presets reprices every product. Backup and restore include `printers` and `storePresets`. Missing keys re-seed the defaults.

## Key UI Pages

| Page | Class | Description |
|------|-------|-------------|
| Navigation shell | `MainNavigationPage` | Side `NavigationRail` on wide windows, bottom `NavigationBar` on narrow ones; 4 tabs |
| Products grid | `HomePage` | Search, category chips, responsive product card grid with image, quick-sale and Etsy link. Shows Etsy final price and net profit |
| Statistics | `StatisticsPage` | Dashboard with totals, best/worst performers, fleet and Etsy preset summary |
| Settings | `SettingsPage` | Electricity, hourly wage, printer fleet, store presets (including price rounding), backup/restore, CSV import |
| Category editor | `CategoryEditPage` | Per-category filament, labor minutes, license, reprint buffer, shipping, profit, variation names, price caps |
| Product editor | `ProductDetailPage` | Variations as days + hours, ads toggle, shipping pass-through, layered breakdown |
| Spreadsheet | `SpreadsheetPage` | Category rates plus electricity and hourly wage; recalculates every store |

## Common Development Commands

```bash
# Install dependencies
flutter pub get

# Lint / static analysis
flutter analyze

# Run in browser (development)
flutter run -d chrome

# Build for web production
flutter build web --release --base-href /pricetool/

# Pricing quote tests
flutter test test/pricing_test.dart
```

## CI/CD Pipeline

The `.github/workflows/deploy.yml` workflow triggers on every push to `main`:
1. Checks out the repo
2. Sets up Flutter stable (`3.x`)
3. Runs `flutter pub get`
4. Builds with `flutter build web --release --base-href /${{ github.event.repository.name }}/`
5. Deploys the `./build/web` directory to the `gh-pages` branch via `peaceiris/actions-gh-pages@v3`

## Known Issues / Workarounds

### `pubspec.yaml`: Dependencies in wrong section
Several runtime packages are listed under `dev_dependencies` instead of `dependencies` in `pubspec.yaml`:
- `flutter_bloc`, `hive`, `hive_flutter`, `path_provider`, `uuid`, `url_launcher`, `intl`, `file_picker`, `file_saver`

**Why it still works**: For a standalone compiled Flutter app, `flutter build web` includes all imported packages regardless of which section they're in. However, this is technically incorrect and would break if this package were ever used as a library dependency. When adding new runtime packages, place them under `dependencies:`, not `dev_dependencies:`.

### Hive Adapters
Hive adapters are written manually (no code generation). When adding new `@HiveField` annotations to existing models, you must also update the corresponding `TypeAdapter.read()` and `write()` methods in Part 2, and handle missing fields gracefully for backward compatibility (use `fields.containsKey(n) ? ... : defaultValue`).

### Single-File Limitation
The entire application is one large file. When making changes, be careful about:
- Maintaining the existing section comments (`// --- Part X: ... ---`)
- Not breaking Hive type IDs (they must remain stable across app versions)

## Coding Conventions

- Use `const` constructors wherever possible
- Widget classes follow Flutter naming: `class FooPage extends StatefulWidget` / `class _FooPageState extends State<FooPage>`
- Helper widgets use underscore prefix: `class _StatCard extends StatelessWidget`
- JSON serialization: every model has `toJson()` and `fromJson()` methods; use `(json['field'] as num? ?? defaultValue).toDouble()` pattern for nullable/legacy fields
- Theme colors: use `Theme.of(context).colorScheme` or the constants already defined in `MyApp`
- Use `BlocBuilder<DataBloc, DataState>` to read state; dispatch events via `context.read<DataBloc>().add(...)`
- Date formatting uses `intl` package (`DateFormat`, `NumberFormat`)
