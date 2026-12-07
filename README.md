# Etsy Pricing Calculator

A modern Flutter application for calculating optimal pricing for Etsy products with comprehensive profit tracking and statistics.

## Features

### 💰 Pricing Calculator
- Calculate prices for three product variations (Small, Medium, Large)
- Account for filament costs, electricity, labor, licensing, and shipping
- Automatic Etsy fee calculations
- Target profit margin settings
- Baked-in shipping covers shipping, its store fees, and its return allowance
  without adding a profit margin to those amounts. Rounding and price caps can
  affect the actual profit.
- Sale price previews (15% and 25% off)

### 📊 Statistics Dashboard
- Track total products and variations
- Monitor average profit per product
- View total potential revenue
- Identify best and worst performing products
- Visual cost breakdown
- Financial overview with key metrics

### 🎨 Modern UI
- Material 3 design with dark theme
- Bottom navigation bar for easy access
- Search functionality for products
- Responsive card-based layout
- Smooth animations and transitions

### 💾 Data Management
- Backup your data to JSON
- Restore from previous backups
- Cloud-friendly data format
- Leaving a product with unsaved edits offers Save, Discard, or Cancel.

### 🔗 Integration Features
- Store product images (via URL), including images hosted on sites that do not allow cross-origin fetches
- Link to Etsy listings
- Quick access to online stores

## Getting Started

This is a Flutter application. To run it locally:

1. Install Flutter SDK from [flutter.dev](https://flutter.dev)
2. Clone this repository
3. Run `flutter pub get` to install dependencies
4. Run `flutter run` to start the application

For web deployment:
```bash
flutter build web
```

After updating the pricing calculation, use **Spreadsheet → Apply Changes &
Recalculate All Prices** to update existing saved products.

## Technologies Used
- Flutter & Dart
- flutter_bloc for state management
- Hive for local storage
- Material 3 design system

## License
This project is open source and available for personal and commercial use.
