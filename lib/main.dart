import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';
import 'dart:convert';
import 'dart:math' as math;
import 'package:intl/intl.dart';

// --- Platform Specific Packages for Backup/Restore ---
import 'package:file_picker/file_picker.dart';
import 'package:file_saver/file_saver.dart';


// --- Part 1: Database Models ---

@HiveType(typeId: 3)
class Category extends HiveObject {
  @HiveField(0)
  late String id;
  @HiveField(1)
  late String name;
  @HiveField(2)
  late double filamentCostPerKg;
  @HiveField(5)
  late double shippingCost;
  /// Profit as a percent of the final price (not of cost).
  @HiveField(6)
  late double profitMargin;
  @HiveField(10)
  late double smallPriceCap;
  @HiveField(13)
  late double multicolorSmallPriceCap;
  @HiveField(14)
  late double multicolorSmallPriceMin;
  @HiveField(15)
  List<String>? variationSizeNames;
  /// Yearly license cost for this category (e.g. $150/yr).
  @HiveField(16)
  late double licensePerYear;
  /// Models expected to sell per year; license per model = licensePerYear / this.
  @HiveField(17)
  late double licenseUnitsPerYear;
  /// Minutes of hands-on labor per variation, priced at the global hourly wage.
  @HiveField(18)
  late double laborMinutes;
  @HiveField(19)
  late double reprintBufferPct;

  /// The ordered list of size names for this category.
  /// Defaults to ['Small', 'Medium', 'Large'] if not set.
  List<String> get effectiveSizeNames => variationSizeNames ?? ['Small', 'Medium', 'Large'];

  Category({
    required this.id,
    required this.name,
    this.filamentCostPerKg = 17.50,
    this.shippingCost = 2.00,
    this.profitMargin = 50.0,
    this.licensePerYear = 150.0,
    this.licenseUnitsPerYear = 50.0,
    this.laborMinutes = 15.0,
    this.reprintBufferPct = 4.0,
    this.smallPriceCap = 0,
    this.multicolorSmallPriceCap = 0,
    this.multicolorSmallPriceMin = 0,
    this.variationSizeNames,
  });

  // For JSON serialization
  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'filamentCostPerKg': filamentCostPerKg,
    'shippingCost': shippingCost,
    'profitMargin': profitMargin,
    'licensePerYear': licensePerYear,
    'licenseUnitsPerYear': licenseUnitsPerYear,
    'laborMinutes': laborMinutes,
    'reprintBufferPct': reprintBufferPct,
    'smallPriceCap': smallPriceCap,
    'multicolorSmallPriceCap': multicolorSmallPriceCap,
    'multicolorSmallPriceMin': multicolorSmallPriceMin,
    'variationSizeNames': variationSizeNames,
  };

  factory Category.fromJson(Map<String, dynamic> json) => Category(
    id: json['id'] as String,
    name: json['name'] as String,
    filamentCostPerKg: (json['filamentCostPerKg'] as num).toDouble(),
    shippingCost: (json['shippingCost'] as num).toDouble(),
    profitMargin: (json['profitMargin'] as num).toDouble(),
    licensePerYear: (json['licensePerYear'] as num? ?? 150).toDouble(),
    licenseUnitsPerYear: (json['licenseUnitsPerYear'] as num? ?? 50).toDouble(),
    laborMinutes: (json['laborMinutes'] as num? ?? 15).toDouble(),
    reprintBufferPct: (json['reprintBufferPct'] as num? ?? 4).toDouble(),
    smallPriceCap: (json['smallPriceCap'] as num? ?? 0).toDouble(),
    multicolorSmallPriceCap: (json['multicolorSmallPriceCap'] as num? ?? 0).toDouble(),
    multicolorSmallPriceMin: (json['multicolorSmallPriceMin'] as num? ?? 0).toDouble(),
    variationSizeNames: json['variationSizeNames'] != null
        ? (json['variationSizeNames'] as List).cast<String>()
        : null,
  );
}

@HiveType(typeId: 2)
class ProductVariation extends HiveObject {
  @HiveField(0)
  late double printTimeHours;
  @HiveField(1)
  late double filamentGrams;
  @HiveField(2)
  late double etsyPrice;
  @HiveField(3) // New field to store the calculated profit
  late double profit;
  @HiveField(4) // Field to store the original unadjusted price
  late double originalPrice;
  @HiveField(5) // Number of models (used for multicolor batch pricing)
  late int numberOfModels;
  @HiveField(6)
  Map<String, double>? pricesByStore;
  @HiveField(7)
  Map<String, double>? costsByStore;

  ProductVariation({
    this.printTimeHours = 0.0,
    this.filamentGrams = 0.0,
    this.etsyPrice = 0.0,
    this.profit = 0.0,
    this.originalPrice = 0.0,
    this.numberOfModels = 1,
    this.pricesByStore,
    this.costsByStore,
  });

  int get printDays => printTimeHours <= 0 ? 0 : printTimeHours ~/ 24;

  double get printRemainderHours {
    if (printTimeHours <= 0) return 0;
    final remainder = printTimeHours - (printDays * 24);
    return (remainder * 100).round() / 100;
  }
  
  // For JSON serialization
  Map<String, dynamic> toJson() => {
    'printTimeHours': printTimeHours,
    'filamentGrams': filamentGrams,
    'etsyPrice': etsyPrice,
    'profit': profit,
    'originalPrice': originalPrice,
    'numberOfModels': numberOfModels,
    'pricesByStore': pricesByStore,
    'costsByStore': costsByStore,
  };

  factory ProductVariation.fromJson(Map<String, dynamic> json) => ProductVariation(
    printTimeHours: (json['printTimeHours'] as num).toDouble(),
    filamentGrams: (json['filamentGrams'] as num).toDouble(),
    etsyPrice: (json['etsyPrice'] as num? ?? 0.0).toDouble(), // Handle legacy data
    profit: (json['profit'] as num? ?? 0.0).toDouble(), // Handle legacy data
    originalPrice: (json['originalPrice'] as num? ?? 0.0).toDouble(), // Handle legacy data
    numberOfModels: (json['numberOfModels'] as num? ?? 1).toInt(), // Handle legacy data
    pricesByStore: _doubleMapFromJson(json['pricesByStore']),
    costsByStore: _doubleMapFromJson(json['costsByStore']),
  );
}

Map<String, double>? _doubleMapFromJson(dynamic raw) {
  if (raw is! Map) return null;
  return raw.map((key, value) => MapEntry(key.toString(), (value as num).toDouble()));
}

Map<String, double>? _doubleMapFromHive(dynamic raw) {
  if (raw is! Map) return null;
  return raw.map((key, value) => MapEntry(key.toString(), (value as num).toDouble()));
}

@HiveType(typeId: 0)
class Product extends HiveObject {
  @HiveField(0)
  late String id;
  @HiveField(1)
  late String name;
  @HiveField(2)
  late ProductVariation smallVariation;
  @HiveField(3)
  late ProductVariation mediumVariation;
  @HiveField(4)
  late ProductVariation largeVariation;
  @HiveField(5)
  late String? imageUrl;
  @HiveField(6)
  late String? listingUrl;
  @HiveField(7)
  late int totalSales;
  @HiveField(8)
  late double totalRevenue;
  @HiveField(9)
  late String categoryId;
  @HiveField(10)
  ProductVariation? smallMulticolorVariation;
  @HiveField(11)
  ProductVariation? mediumMulticolorVariation;
  @HiveField(12)
  ProductVariation? largeMulticolorVariation;
  @HiveField(13)
  List<ProductVariation>? additionalVariations;
  @HiveField(14)
  List<String>? additionalVariationNames;
  @HiveField(15)
  late bool runOffsiteAds;
  @HiveField(16)
  late double shippingPassThroughPct;

  Product({
    required this.id,
    required this.name,
    required this.smallVariation,
    required this.mediumVariation,
    required this.largeVariation,
    this.imageUrl,
    this.listingUrl,
    this.totalSales = 0,
    this.totalRevenue = 0.0,
    required this.categoryId,
    this.smallMulticolorVariation,
    this.mediumMulticolorVariation,
    this.largeMulticolorVariation,
    this.additionalVariations,
    this.additionalVariationNames,
    this.runOffsiteAds = true,
    this.shippingPassThroughPct = 100,
  });

  // For JSON serialization
  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'smallVariation': smallVariation.toJson(),
    'mediumVariation': mediumVariation.toJson(),
    'largeVariation': largeVariation.toJson(),
    'imageUrl': imageUrl,
    'listingUrl': listingUrl,
    'totalSales': totalSales,
    'totalRevenue': totalRevenue,
    'categoryId': categoryId,
    'smallMulticolorVariation': smallMulticolorVariation?.toJson(),
    'mediumMulticolorVariation': mediumMulticolorVariation?.toJson(),
    'largeMulticolorVariation': largeMulticolorVariation?.toJson(),
    'additionalVariations': additionalVariations?.map((v) => v.toJson()).toList(),
    'additionalVariationNames': additionalVariationNames,
    'runOffsiteAds': runOffsiteAds,
    'shippingPassThroughPct': shippingPassThroughPct,
  };

  factory Product.fromJson(Map<String, dynamic> json) => Product(
    id: json['id'] as String,
    name: json['name'] as String,
    smallVariation: ProductVariation.fromJson(json['smallVariation']),
    mediumVariation: ProductVariation.fromJson(json['mediumVariation']),
    largeVariation: ProductVariation.fromJson(json['largeVariation']),
    imageUrl: json['imageUrl'] as String?,
    listingUrl: json['listingUrl'] as String?,
    totalSales: (json['totalSales'] as num? ?? 0).toInt(),
    totalRevenue: (json['totalRevenue'] as num? ?? 0.0).toDouble(),
    categoryId: json['categoryId'] as String? ?? 'default_3d_models', // Default for backward compatibility
    smallMulticolorVariation: json['smallMulticolorVariation'] != null 
        ? ProductVariation.fromJson(json['smallMulticolorVariation'])
        : null,
    mediumMulticolorVariation: json['mediumMulticolorVariation'] != null 
        ? ProductVariation.fromJson(json['mediumMulticolorVariation'])
        : null,
    largeMulticolorVariation: json['largeMulticolorVariation'] != null 
        ? ProductVariation.fromJson(json['largeMulticolorVariation'])
        : null,
    additionalVariations: json['additionalVariations'] != null
        ? (json['additionalVariations'] as List).map((v) => ProductVariation.fromJson(v as Map<String, dynamic>)).toList()
        : null,
    additionalVariationNames: json['additionalVariationNames'] != null
        ? (json['additionalVariationNames'] as List).cast<String>()
        : null,
    runOffsiteAds: json['runOffsiteAds'] as bool? ?? true,
    shippingPassThroughPct: (json['shippingPassThroughPct'] as num? ?? 100).toDouble(),
  );
}

@HiveType(typeId: 1)
class Settings extends HiveObject {
  @HiveField(0)
  late double electricityCostKwh;
  /// Global hourly wage used for per-category labor (minutes × wage / 60).
  @HiveField(5)
  late double hourlyWage;

  Settings.defaults() {
    electricityCostKwh = 0.15;
    hourlyWage = 26.0;
  }

  // For JSON serialization
  Map<String, dynamic> toJson() => {
    'electricityCostKwh': electricityCostKwh,
    'hourlyWage': hourlyWage,
  };

  factory Settings.fromJson(Map<String, dynamic> json) {
    return Settings.defaults()
      ..electricityCostKwh = (json['electricityCostKwh'] as num? ?? 0.15).toDouble()
      ..hourlyWage = (json['hourlyWage'] as num? ?? 26.0).toDouble();
  }
}

@HiveType(typeId: 4)
class Printer extends HiveObject {
  @HiveField(0)
  late String id;
  @HiveField(1)
  late String name;
  @HiveField(2)
  late double watts;
  @HiveField(3)
  late double wearPerHour;

  Printer({
    required this.id,
    required this.name,
    required this.watts,
    this.wearPerHour = 0.35,
  });

  static List<Printer> defaultFleet() => [
    Printer(id: 'qidi-q2', name: 'Qidi Q2', watts: 260, wearPerHour: 0.35),
    Printer(id: 'qidi-max4-1', name: 'Qidi Max4 #1', watts: 350, wearPerHour: 0.35),
    Printer(id: 'qidi-max4-2', name: 'Qidi Max4 #2', watts: 350, wearPerHour: 0.35),
    Printer(id: 'ender3-sprite', name: 'Ender 3 Pro (Sprite Extruder)', watts: 145, wearPerHour: 0.35),
  ];

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'watts': watts,
    'wearPerHour': wearPerHour,
  };

  factory Printer.fromJson(Map<String, dynamic> json) => Printer(
    id: json['id'] as String,
    name: json['name'] as String,
    watts: (json['watts'] as num? ?? 200).toDouble(),
    wearPerHour: (json['wearPerHour'] as num? ?? 0.35).toDouble(),
  );
}

@HiveType(typeId: 5)
class StorePreset extends HiveObject {
  static const String etsyId = 'etsy';
  static const String shopifyId = 'shopify';

  @HiveField(0)
  late String id;
  @HiveField(1)
  late String name;
  @HiveField(2)
  late double listingFee;
  @HiveField(3)
  late double itemTxPct;
  @HiveField(4)
  late double shipTxPct;
  @HiveField(5)
  late double payProcPct;
  @HiveField(6)
  late double payProcFixed;
  @HiveField(7)
  late double offsiteAdsPct;
  @HiveField(8)
  late bool etsyPlusEnabled;
  @HiveField(9)
  late double etsyPlusMonthly;
  @HiveField(10)
  late double dailyOrders;
  @HiveField(11)
  late bool freeShippingEnabled;
  @HiveField(12)
  late double freeShippingThreshold;
  @HiveField(13)
  late double returnRatePct;
  /// How final prices are rounded. One of the round* constants below.
  @HiveField(14)
  late String priceRounding;
  /// Flat shipping absorbed into the item price when free shipping applies.
  /// Null uses the category's shipping estimate × pass-through.
  @HiveField(15)
  double? freeShippingBakeIn;

  static const String roundEvenDollar = 'evenDollar';
  static const String roundEndNine = 'endNine';
  static const String roundEndZero = 'endZero';
  static const String roundNone = 'none';
  static const Map<String, String> roundingLabels = {
    roundEvenDollar: 'Even dollar (.00, even)',
    roundEndZero: '.00 (any dollar)',
    roundEndNine: '.99',
    roundNone: 'No rounding (cents)',
  };

  StorePreset({
    required this.id,
    required this.name,
    this.listingFee = 0.20,
    this.itemTxPct = 6.5,
    this.shipTxPct = 6.5,
    this.payProcPct = 3.0,
    this.payProcFixed = 0.25,
    this.offsiteAdsPct = 3.0,
    this.etsyPlusEnabled = true,
    this.etsyPlusMonthly = 10.0,
    this.dailyOrders = 3.0,
    this.freeShippingEnabled = true,
    this.freeShippingThreshold = 35.0,
    this.returnRatePct = 3.0,
    this.priceRounding = roundEvenDollar,
    this.freeShippingBakeIn,
  });

  factory StorePreset.etsy() => StorePreset(id: etsyId, name: 'Etsy');

  /// Shopify Basic ($39/mo): card rate 2.9% + $0.30, no listing fee, no
  /// transaction fee with Shopify Payments. The plan fee reuses the
  /// monthly-plan fields.
  factory StorePreset.shopify() => StorePreset(
    id: shopifyId,
    name: 'Shopify',
    listingFee: 0,
    itemTxPct: 0,
    shipTxPct: 0,
    payProcPct: 2.9,
    payProcFixed: 0.30,
    offsiteAdsPct: 0,
    etsyPlusEnabled: true,
    etsyPlusMonthly: 39,
    freeShippingEnabled: true,
    freeShippingThreshold: 35,
    freeShippingBakeIn: 10,
    priceRounding: roundNone,
  );

  double get etsyPlusPerOrder {
    if (!etsyPlusEnabled) return 0;
    final orders = dailyOrders < 0.1 ? 0.1 : dailyOrders;
    return etsyPlusMonthly / 30 / orders;
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'listingFee': listingFee,
    'itemTxPct': itemTxPct,
    'shipTxPct': shipTxPct,
    'payProcPct': payProcPct,
    'payProcFixed': payProcFixed,
    'offsiteAdsPct': offsiteAdsPct,
    'etsyPlusEnabled': etsyPlusEnabled,
    'etsyPlusMonthly': etsyPlusMonthly,
    'dailyOrders': dailyOrders,
    'freeShippingEnabled': freeShippingEnabled,
    'freeShippingThreshold': freeShippingThreshold,
    'returnRatePct': returnRatePct,
    'priceRounding': priceRounding,
    'freeShippingBakeIn': freeShippingBakeIn,
  };

  factory StorePreset.fromJson(Map<String, dynamic> json) => StorePreset(
    id: json['id'] as String,
    name: json['name'] as String? ?? 'Store',
    listingFee: (json['listingFee'] as num? ?? 0.20).toDouble(),
    itemTxPct: (json['itemTxPct'] as num? ?? 6.5).toDouble(),
    shipTxPct: (json['shipTxPct'] as num? ?? 6.5).toDouble(),
    payProcPct: (json['payProcPct'] as num? ?? 3.0).toDouble(),
    payProcFixed: (json['payProcFixed'] as num? ?? 0.25).toDouble(),
    offsiteAdsPct: (json['offsiteAdsPct'] as num? ?? 3.0).toDouble(),
    etsyPlusEnabled: json['etsyPlusEnabled'] as bool? ?? true,
    etsyPlusMonthly: (json['etsyPlusMonthly'] as num? ?? 10).toDouble(),
    dailyOrders: (json['dailyOrders'] as num? ?? 3).toDouble(),
    freeShippingEnabled: json['freeShippingEnabled'] as bool? ?? true,
    freeShippingThreshold: (json['freeShippingThreshold'] as num? ?? 35).toDouble(),
    returnRatePct: (json['returnRatePct'] as num? ?? 3).toDouble(),
    priceRounding: json['priceRounding'] as String? ?? roundEvenDollar,
    freeShippingBakeIn: (json['freeShippingBakeIn'] as num?)?.toDouble(),
  );
}

// --- Part 2: Manual Hive Type Adapters ---

class CategoryAdapter extends TypeAdapter<Category> {
  @override
  final int typeId = 3;

  @override
  Category read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return Category(
      id: fields[0] as String,
      name: fields[1] as String,
      filamentCostPerKg: fields[2] as double,
      shippingCost: fields[5] as double,
      profitMargin: fields[6] as double,
      smallPriceCap: fields.containsKey(10) ? fields[10] as double : 0,
      multicolorSmallPriceCap: fields.containsKey(13) ? fields[13] as double : 0,
      multicolorSmallPriceMin: fields.containsKey(14) ? fields[14] as double : 0,
      variationSizeNames: fields.containsKey(15) ? (fields[15] as List?)?.cast<String>() : null,
      licensePerYear: fields.containsKey(16) ? fields[16] as double : 150,
      licenseUnitsPerYear: fields.containsKey(17) ? fields[17] as double : 50,
      laborMinutes: fields.containsKey(18) ? fields[18] as double : 15,
      reprintBufferPct: fields.containsKey(19) ? fields[19] as double : 4,
    );
  }

  @override
  void write(BinaryWriter writer, Category obj) {
    writer
      ..writeByte(13)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.name)
      ..writeByte(2)
      ..write(obj.filamentCostPerKg)
      ..writeByte(5)
      ..write(obj.shippingCost)
      ..writeByte(6)
      ..write(obj.profitMargin)
      ..writeByte(10)
      ..write(obj.smallPriceCap)
      ..writeByte(13)
      ..write(obj.multicolorSmallPriceCap)
      ..writeByte(14)
      ..write(obj.multicolorSmallPriceMin)
      ..writeByte(15)
      ..write(obj.variationSizeNames)
      ..writeByte(16)
      ..write(obj.licensePerYear)
      ..writeByte(17)
      ..write(obj.licenseUnitsPerYear)
      ..writeByte(18)
      ..write(obj.laborMinutes)
      ..writeByte(19)
      ..write(obj.reprintBufferPct);
  }
}

class ProductVariationAdapter extends TypeAdapter<ProductVariation> {
  @override
  final int typeId = 2;

  @override
  ProductVariation read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return ProductVariation(
      printTimeHours: fields[0] as double,
      filamentGrams: fields[1] as double,
      etsyPrice: fields[2] as double,
      profit: fields.containsKey(3) ? fields[3] as double : 0.0, // Backwards compatible
      originalPrice: fields.containsKey(4) ? fields[4] as double : 0.0, // Backwards compatible
      numberOfModels: fields.containsKey(5) ? fields[5] as int : 1, // Backwards compatible
      pricesByStore: fields.containsKey(6) ? _doubleMapFromHive(fields[6]) : null,
      costsByStore: fields.containsKey(7) ? _doubleMapFromHive(fields[7]) : null,
    );
  }

  @override
  void write(BinaryWriter writer, ProductVariation obj) {
    writer
      ..writeByte(8) // Total number of fields being serialized
      ..writeByte(0)
      ..write(obj.printTimeHours)
      ..writeByte(1)
      ..write(obj.filamentGrams)
      ..writeByte(2)
      ..write(obj.etsyPrice)
      ..writeByte(3)
      ..write(obj.profit)
      ..writeByte(4)
      ..write(obj.originalPrice)
      ..writeByte(5)
      ..write(obj.numberOfModels)
      ..writeByte(6)
      ..write(obj.pricesByStore)
      ..writeByte(7)
      ..write(obj.costsByStore);
  }
}

class ProductAdapter extends TypeAdapter<Product> {
  @override
  final int typeId = 0;

  @override
  Product read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return Product(
      id: fields[0] as String,
      name: fields[1] as String,
      smallVariation: fields[2] as ProductVariation,
      mediumVariation: fields[3] as ProductVariation,
      largeVariation: fields[4] as ProductVariation,
      imageUrl: fields[5] as String?,
      listingUrl: fields[6] as String?,
      totalSales: fields.containsKey(7) ? fields[7] as int : 0,
      totalRevenue: fields.containsKey(8) ? fields[8] as double : 0.0,
      categoryId: fields.containsKey(9) ? fields[9] as String : 'default_3d_models',
      smallMulticolorVariation: fields.containsKey(10) ? fields[10] as ProductVariation? : null,
      mediumMulticolorVariation: fields.containsKey(11) ? fields[11] as ProductVariation? : null,
      largeMulticolorVariation: fields.containsKey(12) ? fields[12] as ProductVariation? : null,
      additionalVariations: fields.containsKey(13) ? (fields[13] as List?)?.cast<ProductVariation>() : null,
      additionalVariationNames: fields.containsKey(14) ? (fields[14] as List?)?.cast<String>() : null,
      runOffsiteAds: fields.containsKey(15) ? fields[15] as bool : true,
      shippingPassThroughPct: fields.containsKey(16) ? fields[16] as double : 100.0,
    );
  }

  @override
  void write(BinaryWriter writer, Product obj) {
    writer
      ..writeByte(17)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.name)
      ..writeByte(2)
      ..write(obj.smallVariation)
      ..writeByte(3)
      ..write(obj.mediumVariation)
      ..writeByte(4)
      ..write(obj.largeVariation)
      ..writeByte(5)
      ..write(obj.imageUrl)
      ..writeByte(6)
      ..write(obj.listingUrl)
      ..writeByte(7)
      ..write(obj.totalSales)
      ..writeByte(8)
      ..write(obj.totalRevenue)
      ..writeByte(9)
      ..write(obj.categoryId)
      ..writeByte(10)
      ..write(obj.smallMulticolorVariation)
      ..writeByte(11)
      ..write(obj.mediumMulticolorVariation)
      ..writeByte(12)
      ..write(obj.largeMulticolorVariation)
      ..writeByte(13)
      ..write(obj.additionalVariations)
      ..writeByte(14)
      ..write(obj.additionalVariationNames)
      ..writeByte(15)
      ..write(obj.runOffsiteAds)
      ..writeByte(16)
      ..write(obj.shippingPassThroughPct);
  }
}

class SettingsAdapter extends TypeAdapter<Settings> {
    @override
  final int typeId = 1;

  @override
  Settings read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return Settings.defaults()
      ..electricityCostKwh = fields[0] as double
      ..hourlyWage = fields.containsKey(5) ? fields[5] as double : 26.0;
  }

  @override
  void write(BinaryWriter writer, Settings obj) {
    writer
      ..writeByte(2)
      ..writeByte(0)
      ..write(obj.electricityCostKwh)
      ..writeByte(5)
      ..write(obj.hourlyWage);
  }
}

class PrinterAdapter extends TypeAdapter<Printer> {
  @override
  final int typeId = 4;

  @override
  Printer read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return Printer(
      id: fields[0] as String,
      name: fields[1] as String,
      watts: fields[2] as double,
      wearPerHour: fields.containsKey(3) ? fields[3] as double : 0.35,
    );
  }

  @override
  void write(BinaryWriter writer, Printer obj) {
    writer
      ..writeByte(4)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.name)
      ..writeByte(2)
      ..write(obj.watts)
      ..writeByte(3)
      ..write(obj.wearPerHour);
  }
}

class StorePresetAdapter extends TypeAdapter<StorePreset> {
  @override
  final int typeId = 5;

  @override
  StorePreset read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return StorePreset(
      id: fields[0] as String,
      name: fields[1] as String,
      listingFee: fields.containsKey(2) ? fields[2] as double : 0.20,
      itemTxPct: fields.containsKey(3) ? fields[3] as double : 6.5,
      shipTxPct: fields.containsKey(4) ? fields[4] as double : 6.5,
      payProcPct: fields.containsKey(5) ? fields[5] as double : 3.0,
      payProcFixed: fields.containsKey(6) ? fields[6] as double : 0.25,
      offsiteAdsPct: fields.containsKey(7) ? fields[7] as double : 3.0,
      etsyPlusEnabled: fields.containsKey(8) ? fields[8] as bool : true,
      etsyPlusMonthly: fields.containsKey(9) ? fields[9] as double : 10.0,
      dailyOrders: fields.containsKey(10) ? fields[10] as double : 3.0,
      freeShippingEnabled: fields.containsKey(11) ? fields[11] as bool : true,
      freeShippingThreshold: fields.containsKey(12) ? fields[12] as double : 35.0,
      returnRatePct: fields.containsKey(13) ? fields[13] as double : 3.0,
      priceRounding: fields.containsKey(14) ? fields[14] as String : StorePreset.roundEvenDollar,
      freeShippingBakeIn: fields.containsKey(15) ? fields[15] as double? : null,
    );
  }

  @override
  void write(BinaryWriter writer, StorePreset obj) {
    writer
      ..writeByte(16)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.name)
      ..writeByte(2)
      ..write(obj.listingFee)
      ..writeByte(3)
      ..write(obj.itemTxPct)
      ..writeByte(4)
      ..write(obj.shipTxPct)
      ..writeByte(5)
      ..write(obj.payProcPct)
      ..writeByte(6)
      ..write(obj.payProcFixed)
      ..writeByte(7)
      ..write(obj.offsiteAdsPct)
      ..writeByte(8)
      ..write(obj.etsyPlusEnabled)
      ..writeByte(9)
      ..write(obj.etsyPlusMonthly)
      ..writeByte(10)
      ..write(obj.dailyOrders)
      ..writeByte(11)
      ..write(obj.freeShippingEnabled)
      ..writeByte(12)
      ..write(obj.freeShippingThreshold)
      ..writeByte(13)
      ..write(obj.returnRatePct)
      ..writeByte(14)
      ..write(obj.priceRounding)
      ..writeByte(15)
      ..write(obj.freeShippingBakeIn);
  }
}


// --- Part 3: State Management (BLoC) ---
abstract class DataEvent {}
class LoadData extends DataEvent {}
class AddProduct extends DataEvent {
  final Product product;
  AddProduct(this.product);
}
class UpdateProduct extends DataEvent {
  final Product product;
  UpdateProduct(this.product);
}
class DeleteProduct extends DataEvent {
    final String id;
    DeleteProduct(this.id);
}
class UpdateSettings extends DataEvent {
  final Settings settings;
  UpdateSettings(this.settings);
}
class AddCategory extends DataEvent {
  final Category category;
  AddCategory(this.category);
}
class UpdateCategory extends DataEvent {
  final Category category;
  UpdateCategory(this.category);
}
class DeleteCategory extends DataEvent {
  final String id;
  DeleteCategory(this.id);
}
class RestoreData extends DataEvent {
  final String jsonData;
  RestoreData(this.jsonData);
}
class IncrementSales extends DataEvent {
  final String productId;
  final double saleAmount;
  IncrementSales(this.productId, this.saleAmount);
}
class RecalculateAllPrices extends DataEvent {
  final Settings settings;
  final List<Category> categories;
  RecalculateAllPrices({required this.settings, required this.categories});
}
class SavePrinters extends DataEvent {
  final List<Printer> printers;
  SavePrinters(this.printers);
}
class SaveStorePresets extends DataEvent {
  final List<StorePreset> presets;
  SaveStorePresets(this.presets);
}
class SaveGlobalPricing extends DataEvent {
  final Settings settings;
  final List<Printer> printers;
  final List<StorePreset> storePresets;
  SaveGlobalPricing({required this.settings, required this.printers, required this.storePresets});
}

class DataState {
  final List<Product> products;
  final Settings settings;
  final List<Category> categories;
  final List<Printer> printers;
  final List<StorePreset> storePresets;
  DataState({
    required this.products,
    required this.settings,
    required this.categories,
    required this.printers,
    required this.storePresets,
  });
}

String encodeBackupData(DataState dataState) => JsonEncoder.withIndent('  ').convert({
      'settings': dataState.settings.toJson(),
      'categories': dataState.categories.map((category) => category.toJson()).toList(),
      'products': dataState.products.map((product) => product.toJson()).toList(),
      'printers': dataState.printers.map((printer) => printer.toJson()).toList(),
      'storePresets': dataState.storePresets.map((preset) => preset.toJson()).toList(),
    });

class DataBloc extends Bloc<DataEvent, DataState> {
  final Box<Product> productBox;
  final Box<Settings> settingsBox;
  final Box<Category> categoryBox;
  final Box<Printer> printerBox;
  final Box<StorePreset> storeBox;

  DataBloc(this.productBox, this.settingsBox, this.categoryBox, this.printerBox, this.storeBox)
      : super(DataState(
          products: [],
          settings: Settings.defaults(),
          categories: [],
          printers: Printer.defaultFleet(),
          storePresets: [StorePreset.etsy()],
        )) {
    on<LoadData>(_onLoadData);
    on<AddProduct>(_onAddProduct);
    on<UpdateProduct>(_onUpdateProduct);
    on<DeleteProduct>(_onDeleteProduct);
    on<UpdateSettings>(_onUpdateSettings);
    on<AddCategory>(_onAddCategory);
    on<UpdateCategory>(_onUpdateCategory);
    on<DeleteCategory>(_onDeleteCategory);
    on<RestoreData>(_onRestoreData);
    on<IncrementSales>(_onIncrementSales);
    on<RecalculateAllPrices>(_onRecalculateAllPrices);
    on<SavePrinters>(_onSavePrinters);
    on<SaveStorePresets>(_onSaveStorePresets);
    on<SaveGlobalPricing>(_onSaveGlobalPricing);
  }

  Future<void> _seedPrintersIfEmpty() async {
    if (printerBox.isEmpty) {
      for (final printer in Printer.defaultFleet()) {
        await printerBox.put(printer.id, printer);
      }
    }
  }

  Future<void> _seedStoresIfEmpty() async {
    if (!storeBox.containsKey(StorePreset.etsyId)) {
      final etsy = StorePreset.etsy();
      await storeBox.put(etsy.id, etsy);
    }
    if (!storeBox.containsKey(StorePreset.shopifyId)) {
      final shopify = StorePreset.shopify();
      await storeBox.put(shopify.id, shopify);
    }
  }

  Future<void> _repriceAll(Settings settings, List<Category> categories) async {
    if (categories.isEmpty) return;
    final printers = printerBox.values.toList();
    final stores = storeBox.values.toList();
    final categoryMap = {for (final category in categories) category.id: category};
    final fallback = categories.first;
    for (final product in productBox.values.toList()) {
      final category = categoryMap[product.categoryId] ?? fallback;
      final updated = computeProductPricing(product, category, settings, printers, stores);
      await productBox.put(updated.id, updated);
    }
  }

  Future<void> _onLoadData(LoadData event, Emitter<DataState> emit) async {
    final products = productBox.values.toList();
    products.sort((a, b) => a.name.compareTo(b.name));
    final settings = settingsBox.get('main', defaultValue: Settings.defaults())!;
    
    // Load categories or create default if none exist
    var categories = categoryBox.values.toList();
    if (categories.isEmpty) {
      final defaultCategory = Category(
        id: 'default_3d_models',
        name: '3D Models',
      );
      await categoryBox.put(defaultCategory.id, defaultCategory);
      categories = [defaultCategory];
    }
    categories.sort((a, b) => a.name.compareTo(b.name));

    await _seedPrintersIfEmpty();
    await _seedStoresIfEmpty();
    final printers = printerBox.values.toList()..sort((a, b) => a.name.compareTo(b.name));
    final stores = storeBox.values.toList()..sort((a, b) => a.name.compareTo(b.name));
    
    emit(DataState(
      products: products,
      settings: settings,
      categories: categories,
      printers: printers,
      storePresets: stores,
    ));
  }

  Future<void> _onAddProduct(AddProduct event, Emitter<DataState> emit) async {
    await productBox.put(event.product.id, event.product);
    add(LoadData());
  }

  Future<void> _onUpdateProduct(UpdateProduct event, Emitter<DataState> emit) async {
    await productBox.put(event.product.id, event.product);
    add(LoadData());
  }
  
  Future<void> _onDeleteProduct(DeleteProduct event, Emitter<DataState> emit) async {
    await productBox.delete(event.id);
    add(LoadData());
  }

  Future<void> _onUpdateSettings(UpdateSettings event, Emitter<DataState> emit) async {
    await settingsBox.put('main', event.settings);
    await _repriceAll(event.settings, categoryBox.values.toList());
    add(LoadData());
  }

  Future<void> _onAddCategory(AddCategory event, Emitter<DataState> emit) async {
    await categoryBox.put(event.category.id, event.category);
    add(LoadData());
  }

  Future<void> _onUpdateCategory(UpdateCategory event, Emitter<DataState> emit) async {
    await categoryBox.put(event.category.id, event.category);
    final settings = settingsBox.get('main', defaultValue: Settings.defaults())!;
    await _repriceAll(settings, categoryBox.values.toList());
    add(LoadData());
  }

  Future<void> _onDeleteCategory(DeleteCategory event, Emitter<DataState> emit) async {
    // Don't allow deletion of the last category
    if (categoryBox.length <= 1) {
      return;
    }
    
    // Reassign products from deleted category to the first remaining category
    final products = productBox.values.where((p) => p.categoryId == event.id).toList();
    if (products.isNotEmpty) {
      final remainingCategories = categoryBox.values.where((c) => c.id != event.id).toList();
      if (remainingCategories.isNotEmpty) {
        final newCategoryId = remainingCategories.first.id;
        for (var product in products) {
          product.categoryId = newCategoryId;
          await productBox.put(product.id, product);
        }
      }
    }
    
    await categoryBox.delete(event.id);
    final settings = settingsBox.get('main', defaultValue: Settings.defaults())!;
    await _repriceAll(settings, categoryBox.values.toList());
    add(LoadData());
  }

  Future<void> _onRestoreData(RestoreData event, Emitter<DataState> emit) async {
    try {
      final data = jsonDecode(event.jsonData) as Map<String, dynamic>;
      
      // Restore Settings
      final settingsData = data['settings'] as Map<String, dynamic>?;
      if (settingsData != null) {
        await settingsBox.put('main', Settings.fromJson(settingsData));
      }

      // Restore Categories
      final categoriesData = data['categories'] as List?;
      if (categoriesData != null && categoriesData.isNotEmpty) {
        final newCategories = categoriesData.map((c) => Category.fromJson(c)).toList();
        await categoryBox.clear();
        for (var category in newCategories) {
          await categoryBox.put(category.id, category);
        }
      } else {
        // If no categories in backup, create default and migrate old settings
        await categoryBox.clear();
        final defaultCategory = Category(
          id: 'default_3d_models',
          name: '3D Models',
        );
        
        // Migrate old settings values if they exist
        if (settingsData != null && settingsData.containsKey('filamentCostPerKg')) {
          defaultCategory.filamentCostPerKg = (settingsData['filamentCostPerKg'] as num? ?? 17.50).toDouble();
          defaultCategory.shippingCost = (settingsData['shippingCost'] as num? ?? 2.00).toDouble();
          defaultCategory.profitMargin = (settingsData['profitMargin'] as num? ?? 50.0).toDouble();
        }
        
        await categoryBox.put(defaultCategory.id, defaultCategory);
      }

      // Restore Products
      final productsData = data['products'] as List;
      final newProducts = productsData.map((p) => Product.fromJson(p)).toList();
      await productBox.clear();
      for (var product in newProducts) {
        await productBox.put(product.id, product);
      }

      final printersData = data['printers'] as List?;
      await printerBox.clear();
      if (printersData != null && printersData.isNotEmpty) {
        for (final printer in printersData.map((item) => Printer.fromJson(item as Map<String, dynamic>))) {
          await printerBox.put(printer.id, printer);
        }
      }
      await _seedPrintersIfEmpty();

      final storesData = data['storePresets'] as List?;
      await storeBox.clear();
      if (storesData != null && storesData.isNotEmpty) {
        for (final preset in storesData.map((item) => StorePreset.fromJson(item as Map<String, dynamic>))) {
          await storeBox.put(preset.id, preset);
        }
      }
      await _seedStoresIfEmpty();

      final restoredSettings = settingsBox.get('main', defaultValue: Settings.defaults())!;
      await _repriceAll(restoredSettings, categoryBox.values.toList());
      
      add(LoadData());
    } catch (e) {
      // Handle potential errors during restore
      print("Error restoring data: $e");
    }
  }

  Future<void> _onIncrementSales(IncrementSales event, Emitter<DataState> emit) async {
    final product = productBox.get(event.productId);
    if (product != null) {
      product.totalSales += 1;
      product.totalRevenue += event.saleAmount;
      await productBox.put(event.productId, product);
      add(LoadData());
    }
  }

  Future<void> _onRecalculateAllPrices(RecalculateAllPrices event, Emitter<DataState> emit) async {
    await settingsBox.put('main', event.settings);
    for (final category in event.categories) {
      await categoryBox.put(category.id, category);
    }
    // Build a lookup map to avoid O(N×M) firstWhere inside the product loop
    final categoryMap = {for (final c in event.categories) c.id: c};
    final fallback = event.categories.first;
    final printers = printerBox.values.toList();
    final stores = storeBox.values.toList();
    for (final product in productBox.values.toList()) {
      final category = categoryMap[product.categoryId] ?? fallback;
      final updated = computeProductPricing(product, category, event.settings, printers, stores);
      await productBox.put(updated.id, updated);
    }
    add(LoadData());
  }

  Future<void> _replacePrinters(List<Printer> incoming) async {
    final printers = incoming.where((printer) => printer.name.trim().isNotEmpty && printer.id.trim().isNotEmpty).toList();
    final saved = printers.isEmpty ? Printer.defaultFleet() : printers;
    await printerBox.clear();
    for (final printer in saved) {
      await printerBox.put(printer.id, printer);
    }
  }

  Future<void> _replaceStores(List<StorePreset> incoming) async {
    final presets = incoming.where((preset) => preset.name.trim().isNotEmpty && preset.id.trim().isNotEmpty).toList();
    if (!presets.any((preset) => preset.id == StorePreset.etsyId)) {
      presets.insert(0, StorePreset.etsy());
    }
    if (!presets.any((preset) => preset.id == StorePreset.shopifyId)) {
      presets.add(StorePreset.shopify());
    }
    await storeBox.clear();
    for (final preset in presets) {
      await storeBox.put(preset.id, preset);
    }
  }

  Future<void> _onSavePrinters(SavePrinters event, Emitter<DataState> emit) async {
    await _replacePrinters(event.printers);
    final settings = settingsBox.get('main', defaultValue: Settings.defaults())!;
    await _repriceAll(settings, categoryBox.values.toList());
    add(LoadData());
  }

  Future<void> _onSaveStorePresets(SaveStorePresets event, Emitter<DataState> emit) async {
    await _replaceStores(event.presets);
    final settings = settingsBox.get('main', defaultValue: Settings.defaults())!;
    await _repriceAll(settings, categoryBox.values.toList());
    add(LoadData());
  }

  Future<void> _onSaveGlobalPricing(SaveGlobalPricing event, Emitter<DataState> emit) async {
    await settingsBox.put('main', event.settings);
    await _replacePrinters(event.printers);
    await _replaceStores(event.storePresets);
    await _repriceAll(event.settings, categoryBox.values.toList());
    add(LoadData());
  }
}

// --- Main App Entry Point ---
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Hive.initFlutter();
  
  Hive.registerAdapter(CategoryAdapter());
  Hive.registerAdapter(ProductVariationAdapter());
  Hive.registerAdapter(ProductAdapter());
  Hive.registerAdapter(SettingsAdapter());
  Hive.registerAdapter(PrinterAdapter());
  Hive.registerAdapter(StorePresetAdapter());

  final productBox = await Hive.openBox<Product>('products');
  final settingsBox = await Hive.openBox<Settings>('settings');
  final categoryBox = await Hive.openBox<Category>('categories');
  final printerBox = await Hive.openBox<Printer>('printers');
  final storeBox = await Hive.openBox<StorePreset>('storePresets');
  
  runApp(MyApp(
    productBox: productBox,
    settingsBox: settingsBox,
    categoryBox: categoryBox,
    printerBox: printerBox,
    storeBox: storeBox,
  ));
}

class MyApp extends StatelessWidget {
  final Box<Product> productBox;
  final Box<Settings> settingsBox;
  final Box<Category> categoryBox;
  final Box<Printer> printerBox;
  final Box<StorePreset> storeBox;

  const MyApp({
    super.key,
    required this.productBox,
    required this.settingsBox,
    required this.categoryBox,
    required this.printerBox,
    required this.storeBox,
  });

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => DataBloc(productBox, settingsBox, categoryBox, printerBox, storeBox)..add(LoadData()),
      child: MaterialApp(
        title: 'Etsy Pricing Calculator',
        themeMode: ThemeMode.dark,
        darkTheme: _buildDarkTheme(),
        home: const MainNavigationPage(),
      ),
    );
  }
}

// --- Part 2.5: Theme & Shared UI Components ---

const Color kBgColor = Color(0xFF0B0F14);
const Color kSurfaceColor = Color(0xFF131A22);
const Color kSurfaceRaised = Color(0xFF1A2330);
const Color kBorderColor = Color(0xFF243044);
const Color kAccentColor = Color(0xFF00BFA5);
const Color kAccentSoft = Color(0xFF64FFDA);
const Color kMutedText = Color(0xFF8B98A9);

ThemeData _buildDarkTheme() {
  final base = ThemeData(brightness: Brightness.dark, useMaterial3: true);
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(10),
    borderSide: const BorderSide(color: kBorderColor),
  );
  return base.copyWith(
    scaffoldBackgroundColor: kBgColor,
    colorScheme: const ColorScheme.dark(
      primary: kAccentColor,
      onPrimary: Colors.black,
      secondary: kAccentSoft,
      onSecondary: Colors.black,
      surface: kSurfaceColor,
      onSurface: Color(0xFFE6EDF3),
      error: Color(0xFFF85149),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: kSurfaceColor,
      foregroundColor: Color(0xFFE6EDF3),
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: Color(0xFFE6EDF3)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: kSurfaceColor,
      indicatorColor: kAccentColor.withValues(alpha: 0.18),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: kSurfaceColor,
      indicatorColor: kAccentColor.withValues(alpha: 0.18),
      selectedIconTheme: const IconThemeData(color: kAccentColor),
      unselectedIconTheme: const IconThemeData(color: kMutedText),
      selectedLabelTextStyle: const TextStyle(color: kAccentColor, fontWeight: FontWeight.w600),
      unselectedLabelTextStyle: const TextStyle(color: kMutedText),
    ),
    cardTheme: CardThemeData(
      color: kSurfaceColor,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: kBorderColor),
      ),
    ),
    dividerTheme: const DividerThemeData(color: kBorderColor, space: 1),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: kAccentColor,
        foregroundColor: Colors.black,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        elevation: 0,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        side: const BorderSide(color: kBorderColor),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: kAccentColor,
      foregroundColor: Colors.black,
      extendedTextStyle: const TextStyle(fontWeight: FontWeight.w600),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: kSurfaceRaised,
      side: const BorderSide(color: kBorderColor),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: kSurfaceColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: kBorderColor),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: kSurfaceRaised,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: border,
      enabledBorder: border,
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: kAccentColor, width: 1.5),
      ),
    ),
  );
}

// Constrains page content to a readable width on large desktop screens.
class PageContainer extends StatelessWidget {
  final Widget child;
  final double maxWidth;
  final EdgeInsetsGeometry padding;

  const PageContainer({
    super.key,
    required this.child,
    this.maxWidth = 1400,
    this.padding = const EdgeInsets.all(24),
  });

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

// Lays out cards in top-aligned mosaic columns on wide (desktop) screens and
// falls back to a single column on narrow ones. Children keep their natural
// heights and are distributed round-robin so reading order flows left to right.
class MosaicGrid extends StatelessWidget {
  final List<Widget> children;
  final int maxColumns;
  final double minColumnWidth;
  final double spacing;

  const MosaicGrid({
    super.key,
    required this.children,
    this.maxColumns = 2,
    this.minColumnWidth = 420,
    this.spacing = 16,
  });

  List<Widget> _withGaps(List<Widget> items, Widget gap) => [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) gap,
          items[i],
        ],
      ];

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : minColumnWidth * maxColumns;
        var columns = width ~/ minColumnWidth;
        if (columns < 1) columns = 1;
        if (columns > maxColumns) columns = maxColumns;
        if (columns > children.length) columns = children.length;
        if (columns == 1) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: _withGaps(children, SizedBox(height: spacing)),
          );
        }
        final columnItems = List.generate(columns, (_) => <Widget>[]);
        for (var i = 0; i < children.length; i++) {
          columnItems[i % columns].add(children[i]);
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: _withGaps(
            [
              for (final items in columnItems)
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: _withGaps(items, SizedBox(height: spacing)),
                  ),
                ),
            ],
            SizedBox(width: spacing),
          ),
        );
      },
    );
  }
}

// Product image from a URL with loading and failure fallbacks (e.g. CDN blocked or bad link).
class ProductImage extends StatelessWidget {
  final String? url;
  final double width;
  final double height;
  final double borderRadius;
  final IconData fallbackIcon;

  const ProductImage({
    super.key,
    required this.url,
    this.width = 64,
    this.height = 64,
    this.borderRadius = 12,
    this.fallbackIcon = Icons.widgets_outlined,
  });

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final fallback = Center(child: Icon(fallbackIcon, size: height * 0.45, color: primary));
    final trimmed = url?.trim() ?? '';
    final uri = Uri.tryParse(trimmed);
    final isValid = uri != null && uri.hasScheme && (uri.scheme == 'https' || uri.scheme == 'http');

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: Container(
        width: width,
        height: height,
        color: primary.withValues(alpha: 0.08),
        child: isValid
            ? Image.network(
                trimmed,
                webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
                fit: BoxFit.cover,
                width: width,
                height: height,
                loadingBuilder: (context, child, progress) =>
                    progress == null ? child : fallback,
                errorBuilder: (context, error, stackTrace) => fallback,
              )
            : fallback,
      ),
    );
  }
}

// --- Part 3.5: Shared Pricing Business Logic ---
// Machine cost → product cost → store costs = final cost and final price.
// Used by product save, recalculate-all, and settings/category/fleet/store updates.

class ProductCostQuote {
  final double hours;
  final double grams;
  final double filamentCost;
  final double powerCost;
  final double wearCost;
  final double machineCost;
  final double laborCost;
  /// License share per model (yearly license ÷ models sold per year).
  final double licenseShare;
  final double reprintBuffer;
  final double productCost;

  const ProductCostQuote({
    required this.hours,
    required this.grams,
    required this.filamentCost,
    required this.powerCost,
    required this.wearCost,
    required this.machineCost,
    required this.laborCost,
    required this.licenseShare,
    required this.reprintBuffer,
    required this.productCost,
  });
}

class StorePriceQuote {
  final String storeId;
  final String storeName;
  final double finalPrice;
  final double finalCost;
  final double netProfit;
  final double storeCost;
  final double listingFee;
  final double paymentFixed;
  final double etsyPlusPerOrder;
  final double variableFees;
  final double returnAllowance;
  final double absorbedShipping;
  final bool shippingAbsorbed;
  /// Even-dollar price before cap and gap adjustments.
  final double preAdjustmentPrice;

  const StorePriceQuote({
    required this.storeId,
    required this.storeName,
    required this.finalPrice,
    required this.finalCost,
    required this.netProfit,
    required this.storeCost,
    required this.listingFee,
    required this.paymentFixed,
    required this.etsyPlusPerOrder,
    required this.variableFees,
    required this.returnAllowance,
    required this.absorbedShipping,
    required this.shippingAbsorbed,
    required this.preAdjustmentPrice,
  });
}

class VariationSolve {
  final ProductCostQuote product;
  /// Per listed unit, before cap and gap.
  final List<StorePriceQuote> stores;
  final int numberOfModels;

  const VariationSolve({
    required this.product,
    required this.stores,
    required this.numberOfModels,
  });

  StorePriceQuote? forStore(String id) {
    for (final store in stores) {
      if (store.storeId == id) return store;
    }
    return stores.isEmpty ? null : stores.first;
  }
}

class VariationBreakdown {
  final ProductCostQuote product;
  final List<StorePriceQuote> stores;
  final int numberOfModels;

  const VariationBreakdown({
    required this.product,
    required this.stores,
    required this.numberOfModels,
  });
}

double fleetAverageWatts(List<Printer> printers) {
  if (printers.isEmpty) return 0;
  return printers.fold<double>(0, (sum, printer) => sum + printer.watts) / printers.length;
}

double fleetAverageWear(List<Printer> printers) {
  if (printers.isEmpty) return 0;
  return printers.fold<double>(0, (sum, printer) => sum + printer.wearPerHour) / printers.length;
}

String formatPrintTime(double hours) {
  if (hours <= 0) return '0 h';
  final days = hours ~/ 24;
  final remainder = hours - (days * 24);
  final remainderText = remainder == remainder.roundToDouble()
      ? remainder.toStringAsFixed(0)
      : remainder.toStringAsFixed(2);
  if (days <= 0) return '$remainderText h';
  return '$days d $remainderText h';
}

/// Rounds a raw price to the store's rounding mode. Always rounds up so the
/// solved profit is never undercut.
double _roundPrice(double value, String mode) {
  if (value <= 0) return 0;
  switch (mode) {
    case StorePreset.roundEndNine:
      var candidate = value.floorToDouble() + 0.99;
      if (candidate < value - 1e-9) candidate += 1;
      return candidate;
    case StorePreset.roundEndZero:
      return (value - 1e-9).ceilToDouble();
    case StorePreset.roundNone:
      return ((value - 1e-9) * 100).ceilToDouble() / 100;
    default:
      final roundedUp = (value - 1e-9).ceilToDouble();
      return roundedUp % 2 != 0 ? roundedUp + 1 : roundedUp;
  }
}

/// Item transaction + payment processing + offsite ads when enabled.
/// Shipping transaction % is editable on the store, but not added here:
/// free shipping baked into the item price is not charged a second time.
double _variableFeeRate(StorePreset store, bool runOffsiteAds) {
  var pct = store.itemTxPct + store.payProcPct;
  if (runOffsiteAds) pct += store.offsiteAdsPct;
  if (pct < 0) pct = 0;
  if (pct >= 99.9) pct = 99.9;
  return pct / 100;
}

List<StorePreset> _storesOrEtsy(List<StorePreset> stores) =>
    stores.isEmpty ? [StorePreset.etsy()] : stores;

String _primaryStoreId(List<StorePreset> stores) {
  for (final store in stores) {
    if (store.id == StorePreset.etsyId) return store.id;
  }
  return stores.isEmpty ? StorePreset.etsyId : stores.first.id;
}

ProductCostQuote quoteProductCost({
  required double hours,
  required double grams,
  required Category category,
  required Settings settings,
  required List<Printer> printers,
}) {
  final filamentCost = grams * (category.filamentCostPerKg / 1000);
  final powerCost = hours * (fleetAverageWatts(printers) / 1000) * settings.electricityCostKwh;
  final wearCost = hours * fleetAverageWear(printers);
  final machineCost = powerCost + wearCost;
  final laborCost = settings.hourlyWage * (category.laborMinutes / 60);
  final licenseShare = category.licenseUnitsPerYear > 0
      ? category.licensePerYear / category.licenseUnitsPerYear
      : category.licensePerYear;
  final reprintBuffer = (filamentCost + powerCost + wearCost) * (category.reprintBufferPct / 100);
  final productCost = machineCost + filamentCost + laborCost + licenseShare + reprintBuffer;
  return ProductCostQuote(
    hours: hours,
    grams: grams,
    filamentCost: filamentCost,
    powerCost: powerCost,
    wearCost: wearCost,
    machineCost: machineCost,
    laborCost: laborCost,
    licenseShare: licenseShare,
    reprintBuffer: reprintBuffer,
    productCost: productCost,
  );
}

ProductCostQuote _scaleProductCost(ProductCostQuote source, double factor) {
  return ProductCostQuote(
    hours: source.hours,
    grams: source.grams,
    filamentCost: source.filamentCost * factor,
    powerCost: source.powerCost * factor,
    wearCost: source.wearCost * factor,
    machineCost: source.machineCost * factor,
    laborCost: source.laborCost * factor,
    licenseShare: source.licenseShare * factor,
    reprintBuffer: source.reprintBuffer * factor,
    productCost: source.productCost * factor,
  );
}

StorePriceQuote _feesAtPosted({
  required ProductCostQuote product,
  required StorePreset store,
  required double postedPrice,
  required double absorbedShipping,
  required bool runOffsiteAds,
  required double preAdjustmentPrice,
  required bool shippingAbsorbed,
  double? listingFee,
  double? paymentFixed,
  double? etsyPlusPerOrder,
}) {
  final rate = _variableFeeRate(store, runOffsiteAds);
  final listing = listingFee ?? store.listingFee;
  final fixedPayment = paymentFixed ?? store.payProcFixed;
  final plus = etsyPlusPerOrder ?? store.etsyPlusPerOrder;
  final variableFees = postedPrice * rate;
  final returnAllowance = (product.productCost + absorbedShipping) * (store.returnRatePct / 100);
  final storeCost = listing + fixedPayment + plus + variableFees + returnAllowance + absorbedShipping;
  final finalCost = product.productCost + storeCost;
  return StorePriceQuote(
    storeId: store.id,
    storeName: store.name,
    finalPrice: postedPrice,
    finalCost: finalCost,
    netProfit: postedPrice - finalCost,
    storeCost: storeCost,
    listingFee: listing,
    paymentFixed: fixedPayment,
    etsyPlusPerOrder: plus,
    variableFees: variableFees,
    returnAllowance: returnAllowance,
    absorbedShipping: absorbedShipping,
    shippingAbsorbed: shippingAbsorbed,
    preAdjustmentPrice: preAdjustmentPrice,
  );
}

/// Solves the product price for the target margin, then adds shipping at cost.
/// Shipping also covers its variable fees and return allowance, but earns no
/// target profit. Rounding and caps can change the resulting margin.
StorePriceQuote _quoteStoreBatch({
  required ProductCostQuote product,
  required StorePreset store,
  required Category category,
  required bool runOffsiteAds,
  required double shippingPassThroughPct,
}) {
  final variable = _variableFeeRate(store, runOffsiteAds);
  final returnRate = store.returnRatePct / 100;
  final fixed = store.listingFee + store.payProcFixed + store.etsyPlusPerOrder;
  var denom = 1 - variable - category.profitMargin / 100;
  if (denom < 0.05) denom = 0.05;

  final productPrice = (product.productCost * (1 + returnRate) + fixed) / denom;
  double priceFor(double absorbed) =>
      productPrice + absorbed * (1 + returnRate) / (1 - variable);

  final passThrough = shippingPassThroughPct < 0 ? 0.0 : shippingPassThroughPct;
  final candidate = store.freeShippingBakeIn ?? category.shippingCost * (passThrough / 100);
  final roundedWithoutShipping = _roundPrice(priceFor(0), store.priceRounding);
  final absorb = store.freeShippingEnabled &&
      roundedWithoutShipping >= store.freeShippingThreshold &&
      candidate > 0;
  final absorbed = absorb ? candidate : 0.0;
  final solved = _roundPrice(priceFor(absorbed), store.priceRounding);
  return _feesAtPosted(
    product: product,
    store: store,
    postedPrice: solved,
    absorbedShipping: absorbed,
    runOffsiteAds: runOffsiteAds,
    preAdjustmentPrice: solved,
    shippingAbsorbed: absorb,
  );
}

StorePriceQuote _perUnitQuote(StorePriceQuote batch, int models, String rounding) {
  final unitPrice = _roundPrice(batch.finalPrice / models, rounding);
  final factor = 1 / models;
  final rate = batch.finalPrice > 0 ? batch.variableFees / batch.finalPrice : 0.0;
  final variableFees = unitPrice * rate;
  final extraFees = variableFees - batch.variableFees * factor;
  final finalCost = batch.finalCost * factor + extraFees;
  return StorePriceQuote(
    storeId: batch.storeId,
    storeName: batch.storeName,
    finalPrice: unitPrice,
    finalCost: finalCost,
    netProfit: unitPrice - finalCost,
    storeCost: batch.storeCost * factor + extraFees,
    listingFee: batch.listingFee * factor,
    paymentFixed: batch.paymentFixed * factor,
    etsyPlusPerOrder: batch.etsyPlusPerOrder * factor,
    variableFees: variableFees,
    returnAllowance: batch.returnAllowance * factor,
    absorbedShipping: batch.absorbedShipping * factor,
    shippingAbsorbed: batch.shippingAbsorbed,
    preAdjustmentPrice: unitPrice,
  );
}

StorePriceQuote _repricePosted({
  required StorePriceQuote solved,
  required ProductCostQuote product,
  required StorePreset store,
  required double postedPrice,
  required bool runOffsiteAds,
}) {
  if ((postedPrice - solved.finalPrice).abs() < 0.001) return solved;
  return _feesAtPosted(
    product: product,
    store: store,
    postedPrice: postedPrice,
    absorbedShipping: solved.absorbedShipping,
    runOffsiteAds: runOffsiteAds,
    preAdjustmentPrice: solved.preAdjustmentPrice,
    shippingAbsorbed: solved.shippingAbsorbed,
    listingFee: solved.listingFee,
    paymentFixed: solved.paymentFixed,
    etsyPlusPerOrder: solved.etsyPlusPerOrder,
  );
}

/// Quotes one variation. [numberOfModels] > 1 prices the print as a batch,
/// then divides so stored figures are per model.
VariationSolve solveVariation({
  required double hours,
  required double grams,
  int numberOfModels = 1,
  required Category category,
  required Settings settings,
  required List<Printer> printers,
  required List<StorePreset> stores,
  required bool runOffsiteAds,
  required double shippingPassThroughPct,
}) {
  final models = numberOfModels <= 0 ? 1 : numberOfModels;
  final baseBatch = quoteProductCost(
    hours: hours,
    grams: grams,
    category: category,
    settings: settings,
    printers: printers,
  );
  final batch = ProductCostQuote(
    hours: baseBatch.hours,
    grams: baseBatch.grams,
    filamentCost: baseBatch.filamentCost,
    powerCost: baseBatch.powerCost,
    wearCost: baseBatch.wearCost,
    machineCost: baseBatch.machineCost,
    laborCost: baseBatch.laborCost,
    licenseShare: baseBatch.licenseShare * models,
    reprintBuffer: baseBatch.reprintBuffer,
    productCost: baseBatch.productCost + baseBatch.licenseShare * (models - 1),
  );
  final perUnit = <StorePriceQuote>[];
  for (final store in _storesOrEtsy(stores)) {
    final batchQuote = _quoteStoreBatch(
      product: batch,
      store: store,
      category: category,
      runOffsiteAds: runOffsiteAds,
      shippingPassThroughPct: shippingPassThroughPct,
    );
    perUnit.add(models == 1 ? batchQuote : _perUnitQuote(batchQuote, models, store.priceRounding));
  }
  return VariationSolve(
    product: models == 1 ? batch : _scaleProductCost(batch, 1 / models),
    stores: perUnit,
    numberOfModels: models,
  );
}

VariationBreakdown breakdownForVariation({
  required ProductVariation variation,
  required Category category,
  required Settings settings,
  required List<Printer> printers,
  required List<StorePreset> stores,
  required bool runOffsiteAds,
  required double shippingPassThroughPct,
}) {
  if (variation.printTimeHours <= 0 || variation.filamentGrams <= 0) {
    return VariationBreakdown(
      product: quoteProductCost(
        hours: variation.printTimeHours,
        grams: variation.filamentGrams,
        category: category,
        settings: settings,
        printers: printers,
      ),
      stores: const [],
      numberOfModels: variation.numberOfModels <= 0 ? 1 : variation.numberOfModels,
    );
  }
  final solve = solveVariation(
    hours: variation.printTimeHours,
    grams: variation.filamentGrams,
    numberOfModels: variation.numberOfModels,
    category: category,
    settings: settings,
    printers: printers,
    stores: stores,
    runOffsiteAds: runOffsiteAds,
    shippingPassThroughPct: shippingPassThroughPct,
  );
  final active = _storesOrEtsy(stores);
  final explained = <StorePriceQuote>[];
  for (final quote in solve.stores) {
    final posted = variation.pricesByStore?[quote.storeId] ?? quote.finalPrice;
    if ((posted - quote.finalPrice).abs() < 0.001) {
      explained.add(quote);
    } else {
      final store = active.firstWhere((item) => item.id == quote.storeId, orElse: () => active.first);
      explained.add(_repricePosted(
        solved: quote,
        product: solve.product,
        store: store,
        postedPrice: posted,
        runOffsiteAds: runOffsiteAds,
      ));
    }
  }
  return VariationBreakdown(
    product: solve.product,
    stores: explained,
    numberOfModels: solve.numberOfModels,
  );
}

String _quoteMoney(double value) => '\$${value.toStringAsFixed(2)}';

/// Plain-text quote for one variation, matching the layout of the HTML
/// calculator. Figures are per model; the batch line multiplies by the model count.
String buildVariationQuoteText({
  required String title,
  required VariationBreakdown breakdown,
  required Category category,
  required Settings settings,
  required List<Printer> printers,
  required List<StorePreset> stores,
  required bool runOffsiteAds,
}) {
  final p = breakdown.product;
  final models = breakdown.numberOfModels;
  final rule = '-' * 50;
  final buffer = StringBuffer()
    ..writeln('3D Print Quote — $title (${category.name}) | Batch: $models×')
    ..writeln('Offsite Ads: ${runOffsiteAds ? 'ON' : 'OFF'}')
    ..writeln(rule)
    ..writeln(
      'Model: ${_trimNumber(p.grams)}g @ ${_quoteMoney(category.filamentCostPerKg)}/kg | '
      'Print Time: ${p.hours.toStringAsFixed(2)} hrs (${formatPrintTime(p.hours)})',
    )
    ..writeln(
      'Filament: ${_quoteMoney(p.filamentCost)}/ea | '
      'Power (Fleet Average, ${fleetAverageWatts(printers).toStringAsFixed(0)}W @ ${_quoteMoney(settings.electricityCostKwh)}/kWh): ${_quoteMoney(p.powerCost)}/ea',
    )
    ..writeln(
      'Machine Wear (${_quoteMoney(fleetAverageWear(printers))}/hr): ${_quoteMoney(p.wearCost)}/ea | '
      'Labor (${_quoteMoney(settings.hourlyWage)}/hr × ${_trimNumber(category.laborMinutes)}m): ${_quoteMoney(p.laborCost)}/ea',
    )
    ..writeln(
      'License Share (${_quoteMoney(category.licensePerYear)}/yr ÷ ${_trimNumber(category.licenseUnitsPerYear)}): ${_quoteMoney(p.licenseShare)}/ea | '
      'Reprint Buffer (${_trimNumber(category.reprintBufferPct)}%): ${_quoteMoney(p.reprintBuffer)}/ea',
    )
    ..writeln('Product Cost: ${_quoteMoney(p.productCost)}/ea');

  for (final quote in breakdown.stores) {
    final store = stores.firstWhere(
      (item) => item.id == quote.storeId,
      orElse: () => StorePreset.etsy(),
    );
    final fees = quote.listingFee + quote.paymentFixed + quote.etsyPlusPerOrder + quote.variableFees;
    final margin = quote.finalPrice > 0 ? quote.netProfit / quote.finalPrice * 100 : 0.0;
    buffer
      ..writeln(rule)
      ..writeln('${quote.storeName}${store.etsyPlusEnabled ? (store.id == StorePreset.etsyId ? ' (Etsy Plus)' : ' (Monthly plan)') : ''}')
      ..writeln(
        'Free Ship (≥${_quoteMoney(store.freeShippingThreshold)}): '
        '${quote.shippingAbsorbed ? 'YES' : 'NO'} | '
        'Free Ship Absorbed: ${_quoteMoney(quote.absorbedShipping)}/ea',
      )
      ..writeln('Return Buffer (${_trimNumber(store.returnRatePct)}%): ${_quoteMoney(quote.returnAllowance)}/ea')
      ..writeln('Total Store Fees: ${_quoteMoney(fees)}/ea (${_quoteMoney(fees * models)} batch)')
      ..writeln(rule)
      ..writeln(
        'Target Retail Price: ${_quoteMoney(quote.finalPrice)}/ea '
        '(${_quoteMoney(quote.finalPrice * models)} batch)',
      )
      ..writeln(
        'Estimated Net Profit: ${_quoteMoney(quote.netProfit)}/ea '
        '(${_quoteMoney(quote.netProfit * models)} batch) | Margin of final price: ${margin.toStringAsFixed(1)}%',
      );
  }
  return buffer.toString().trimRight();
}

class _PricedSlot {
  final String? name;
  final ProductVariation source;
  final VariationSolve? solve;
  final Map<String, double> posted;
  final bool multicolor;

  _PricedSlot({
    required this.name,
    required this.source,
    required this.solve,
    required this.posted,
    this.multicolor = false,
  });
}

_PricedSlot _slotFor(
  ProductVariation source, {
  String? name,
  bool multicolor = false,
  required Category category,
  required Settings settings,
  required List<Printer> printers,
  required List<StorePreset> stores,
  required Product product,
}) {
  if (source.printTimeHours <= 0 || source.filamentGrams <= 0 || (multicolor && source.numberOfModels <= 0)) {
    return _PricedSlot(name: name, source: source, solve: null, posted: {}, multicolor: multicolor);
  }
  final solve = solveVariation(
    hours: source.printTimeHours,
    grams: source.filamentGrams,
    numberOfModels: multicolor ? source.numberOfModels : 1,
    category: category,
    settings: settings,
    printers: printers,
    stores: stores,
    runOffsiteAds: product.runOffsiteAds,
    shippingPassThroughPct: product.shippingPassThroughPct,
  );
  return _PricedSlot(
    name: name,
    source: source,
    solve: solve,
    posted: {for (final quote in solve.stores) quote.storeId: quote.finalPrice},
    multicolor: multicolor,
  );
}

void _applyCap(Map<String, double> posted, double cap) {
  if (cap <= 0) return;
  for (final id in posted.keys.toList()) {
    final price = posted[id] ?? 0;
    if (price > cap) posted[id] = cap;
  }
}

void _applyMin(Map<String, double> posted, double minimum) {
  if (minimum <= 0) return;
  for (final id in posted.keys.toList()) {
    final price = posted[id] ?? 0;
    if (price > 0 && price < minimum) posted[id] = minimum;
  }
}

ProductVariation _materializeSlot( _PricedSlot slot, List<StorePreset> stores, bool runOffsiteAds) {
  final source = slot.source;
  if (slot.solve == null) {
    return ProductVariation(
      printTimeHours: source.printTimeHours,
      filamentGrams: source.filamentGrams,
      numberOfModels: source.numberOfModels <= 0 ? 1 : source.numberOfModels,
    );
  }
  final active = _storesOrEtsy(stores);
  final prices = <String, double>{};
  final costs = <String, double>{};
  for (final quote in slot.solve!.stores) {
    final posted = slot.posted[quote.storeId] ?? quote.finalPrice;
    final store = active.firstWhere((item) => item.id == quote.storeId, orElse: () => active.first);
    final priced = _repricePosted(
      solved: quote,
      product: slot.solve!.product,
      store: store,
      postedPrice: posted,
      runOffsiteAds: runOffsiteAds,
    );
    prices[quote.storeId] = priced.finalPrice;
    costs[quote.storeId] = priced.finalCost;
  }
  final primaryId = _primaryStoreId(active);
  final etsyPrice = prices[primaryId] ?? (prices.isNotEmpty ? prices.values.first : 0);
  final etsyCost = costs[primaryId] ?? (costs.isNotEmpty ? costs.values.first : 0);
  final original = slot.solve!.forStore(primaryId)?.preAdjustmentPrice ?? etsyPrice;
  return ProductVariation(
    printTimeHours: source.printTimeHours,
    filamentGrams: source.filamentGrams,
    etsyPrice: etsyPrice,
    profit: etsyPrice - etsyCost,
    originalPrice: original,
    numberOfModels: slot.solve!.numberOfModels,
    pricesByStore: prices,
    costsByStore: costs,
  );
}

ProductVariation _legacyFromSlots(List<_PricedSlot> slots, List<ProductVariation> priced, String name, int index) {
  for (var i = 0; i < slots.length; i++) {
    if (slots[i].name == name) return priced[i];
  }
  if (index < priced.length) return priced[index];
  return ProductVariation();
}

/// Recalculates every variation. Preserves sales. Writes the Etsy (or first
/// store) final price and net profit onto [ProductVariation.etsyPrice] and
/// [ProductVariation.profit], and every store onto the by-store maps.
Product computeProductPricing(
  Product product,
  Category category,
  Settings settings,
  List<Printer> printers,
  List<StorePreset> stores,
) {
  final pricingArgs = (
    category: category,
    settings: settings,
    printers: printers,
    stores: stores,
    product: product,
  );

  final hasAdditional = product.additionalVariations != null && product.additionalVariations!.isNotEmpty;
  final List<_PricedSlot> singleSlots;
  if (hasAdditional) {
    final names = product.additionalVariationNames ?? [];
    singleSlots = [
      for (var i = 0; i < product.additionalVariations!.length; i++)
        _slotFor(
          product.additionalVariations![i],
          name: i < names.length ? names[i] : 'Variation ${i + 1}',
          category: pricingArgs.category,
          settings: pricingArgs.settings,
          printers: pricingArgs.printers,
          stores: pricingArgs.stores,
          product: pricingArgs.product,
        ),
    ];
  } else {
    singleSlots = [
      _slotFor(product.smallVariation, name: 'Small', category: category, settings: settings, printers: printers, stores: stores, product: product),
      _slotFor(product.mediumVariation, name: 'Medium', category: category, settings: settings, printers: printers, stores: stores, product: product),
      _slotFor(product.largeVariation, name: 'Large', category: category, settings: settings, printers: printers, stores: stores, product: product),
    ];
  }

  final firstName = category.effectiveSizeNames.isEmpty
      ? null
      : category.effectiveSizeNames.first;
  if (firstName != null && category.smallPriceCap > 0) {
    for (final slot in singleSlots) {
      if (slot.name == firstName && slot.solve != null) {
        _applyCap(slot.posted, category.smallPriceCap);
        break;
      }
    }
  }

  final singleVariations = singleSlots
      .map((slot) => _materializeSlot(slot, stores, product.runOffsiteAds))
      .toList();

  ProductVariation priceMulticolor(ProductVariation? source) {
    if (source == null) return ProductVariation();
    final slot = _slotFor(
      source,
      multicolor: true,
      category: category,
      settings: settings,
      printers: printers,
      stores: stores,
      product: product,
    );
    return _materializeSlot(slot, stores, product.runOffsiteAds);
  }

  var mcSmallSlot = product.smallMulticolorVariation == null
      ? null
      : _slotFor(
          product.smallMulticolorVariation!,
          name: 'Small Multicolor',
          multicolor: true,
          category: category,
          settings: settings,
          printers: printers,
          stores: stores,
          product: product,
        );
  if (mcSmallSlot != null && mcSmallSlot.solve != null) {
    _applyCap(mcSmallSlot.posted, category.multicolorSmallPriceCap);
    _applyMin(mcSmallSlot.posted, category.multicolorSmallPriceMin);
  }

  final small = hasAdditional
      ? _legacyFromSlots(singleSlots, singleVariations, 'Small', 0)
      : singleVariations[0];
  final medium = hasAdditional
      ? _legacyFromSlots(singleSlots, singleVariations, 'Medium', 1)
      : singleVariations[1];
  final large = hasAdditional
      ? _legacyFromSlots(singleSlots, singleVariations, 'Large', 2)
      : singleVariations[2];

  return Product(
    id: product.id,
    name: product.name,
    imageUrl: product.imageUrl,
    listingUrl: product.listingUrl,
    smallVariation: small,
    mediumVariation: medium,
    largeVariation: large,
    categoryId: product.categoryId,
    totalSales: product.totalSales,
    totalRevenue: product.totalRevenue,
    smallMulticolorVariation: mcSmallSlot == null ? null : _materializeSlot(mcSmallSlot, stores, product.runOffsiteAds),
    mediumMulticolorVariation: product.mediumMulticolorVariation == null ? null : priceMulticolor(product.mediumMulticolorVariation),
    largeMulticolorVariation: product.largeMulticolorVariation == null ? null : priceMulticolor(product.largeMulticolorVariation),
    additionalVariations: hasAdditional ? singleVariations : product.additionalVariations,
    additionalVariationNames: product.additionalVariationNames,
    runOffsiteAds: product.runOffsiteAds,
    shippingPassThroughPct: product.shippingPassThroughPct,
  );
}


// --- Part 4: UI Screens ---

// --- Main Navigation Page with Bottom Navigation Bar ---
class MainNavigationPage extends StatefulWidget {
  const MainNavigationPage({super.key});

  @override
  _MainNavigationPageState createState() => _MainNavigationPageState();
}

class _MainNavigationPageState extends State<MainNavigationPage> {
  int _currentIndex = 0;
  
  final List<Widget> _pages = const [
    HomePage(),
    StatisticsPage(),
    SettingsPage(),
    SpreadsheetPage(),
  ];

  @override
  Widget build(BuildContext context) {
    const destinations = [
      NavigationDestination(
        icon: Icon(Icons.inventory_2_outlined),
        selectedIcon: Icon(Icons.inventory_2),
        label: 'Products',
      ),
      NavigationDestination(
        icon: Icon(Icons.analytics_outlined),
        selectedIcon: Icon(Icons.analytics),
        label: 'Statistics',
      ),
      NavigationDestination(
        icon: Icon(Icons.settings_outlined),
        selectedIcon: Icon(Icons.settings),
        label: 'Settings',
      ),
      NavigationDestination(
        icon: Icon(Icons.table_chart_outlined),
        selectedIcon: Icon(Icons.table_chart),
        label: 'Spreadsheet',
      ),
    ];

    void select(int index) => setState(() => _currentIndex = index);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 900;
        if (isWide) {
          return Scaffold(
            body: Row(
              children: [
                NavigationRail(
                  selectedIndex: _currentIndex,
                  onDestinationSelected: select,
                  extended: constraints.maxWidth >= 1280,
                  labelType: constraints.maxWidth >= 1280
                      ? NavigationRailLabelType.none
                      : NavigationRailLabelType.all,
                  leading: const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Icon(Icons.view_in_ar, color: kAccentColor, size: 28),
                  ),
                  destinations: [
                    for (final d in destinations)
                      NavigationRailDestination(
                        icon: d.icon,
                        selectedIcon: d.selectedIcon,
                        label: Text(d.label),
                      ),
                  ],
                ),
                const VerticalDivider(width: 1),
                Expanded(child: _pages[_currentIndex]),
              ],
            ),
          );
        }
        return Scaffold(
          body: _pages[_currentIndex],
          bottomNavigationBar: NavigationBar(
            selectedIndex: _currentIndex,
            onDestinationSelected: select,
            destinations: destinations,
          ),
        );
      },
    );
  }
}

// --- Home Page ---
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  _HomePageState createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  String _searchQuery = '';
  String? _selectedCategoryId; // null means "All Categories"

  Future<void> _launchURL(String? urlString) async {
    if (urlString != null && urlString.isNotEmpty) {
      final Uri url = Uri.parse(urlString);
      if (!await launchUrl(url)) {
        throw Exception('Could not launch $url');
      }
    }
  }
  
  /// One variation's price for every store, e.g. "S: Etsy $35 ($12.34) · Shopify $39 ($10.00)".
  String? _variationPriceText(ProductVariation? variation, String label, List<StorePreset> stores) {
    if (variation == null) return null;
    final entries = <String>[];
    for (final store in stores) {
      final isPrimary = store.id == StorePreset.etsyId;
      final price = variation.pricesByStore?[store.id] ?? (isPrimary ? variation.etsyPrice : null);
      if (price == null || price <= 0) continue;
      final cost = variation.costsByStore?[store.id];
      final profit = cost != null ? price - cost : (isPrimary ? variation.profit : 0.0);
      entries.add('${store.name} \$${price.toStringAsFixed(2)}${cost != null || isPrimary ? ' (\$${profit.toStringAsFixed(2)})' : ''}');
    }
    return entries.isEmpty ? null : '$label: ${entries.join(' · ')}';
  }

  String _formatPrices(Product product, List<StorePreset> stores) {
    final parts = <String>[];
    
    // Use dynamic variations if available (new-style, set by category-driven sizing)
    if (product.additionalVariations != null &&
        product.additionalVariationNames != null &&
        product.additionalVariations!.isNotEmpty) {
      final names = product.additionalVariationNames!;
      final vars = product.additionalVariations!;
      for (int i = 0; i < names.length && i < vars.length; i++) {
        final text = _variationPriceText(vars[i], names[i], stores);
        if (text != null) parts.add(text);
      }
    } else {
      // Legacy: fixed small/medium/large display
      final legacy = {'S': product.smallVariation, 'M': product.mediumVariation, 'L': product.largeVariation};
      for (final entry in legacy.entries) {
        final text = _variationPriceText(entry.value, entry.key, stores);
        if (text != null) parts.add(text);
      }
    }
    
    return parts.join(' | ');
  }

  void _addVariationToAverage(ProductVariation? variation, List<double> prices) {
    if (variation != null && variation.etsyPrice > 0) {
      prices.add(variation.etsyPrice);
    }
  }

  void _showAddSaleDialog(BuildContext context, Product product) {
    final priceController = TextEditingController();
    
    // Calculate average price from all variations (including multicolor)
    final prices = <double>[];
    
    // Add single-color variations (prefer new-style dynamic; fall back to legacy)
    if (product.additionalVariations != null && product.additionalVariations!.isNotEmpty) {
      for (final v in product.additionalVariations!) {
        _addVariationToAverage(v, prices);
      }
    } else {
      if (product.smallVariation.etsyPrice > 0) prices.add(product.smallVariation.etsyPrice);
      if (product.mediumVariation.etsyPrice > 0) prices.add(product.mediumVariation.etsyPrice);
      if (product.largeVariation.etsyPrice > 0) prices.add(product.largeVariation.etsyPrice);
    }
    
    if (prices.isNotEmpty) {
      final avgPrice = prices.reduce((a, b) => a + b) / prices.length;
      priceController.text = avgPrice.toStringAsFixed(2);
    }

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Sale'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Product: ${product.name}'),
            const SizedBox(height: 16),
            TextField(
              controller: priceController,
              decoration: const InputDecoration(
                labelText: 'Sale Amount (\$)',
                prefixText: '\$',
              ),
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              autofocus: true,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              final amount = double.tryParse(priceController.text) ?? 0;
              if (amount > 0) {
                context.read<DataBloc>().add(IncrementSales(product.id, amount));
                Navigator.of(ctx).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Added sale for ${product.name}'),
                    backgroundColor: Colors.green,
                  ),
                );
              }
            },
            child: const Text('Add Sale'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Priced Products'),
      ),
      body: PageContainer(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
        child: Column(
        children: [
          // Search bar
          Padding(
            padding: const EdgeInsets.only(bottom: 16.0),
            child: TextField(
              decoration: InputDecoration(
                hintText: 'Search products...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          setState(() {
                            _searchQuery = '';
                          });
                        },
                      )
                    : null,
              ),
              onChanged: (value) {
                setState(() {
                  _searchQuery = value.toLowerCase();
                });
              },
            ),
          ),
          // Category filter chips
          BlocBuilder<DataBloc, DataState>(
            builder: (context, state) {
              if (state.categories.isEmpty) {
                return const SizedBox.shrink();
              }
              
              return Container(
                height: 50,
                padding: const EdgeInsets.symmetric(horizontal: 16.0),
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    // "All" chip
                    Padding(
                      padding: const EdgeInsets.only(right: 8.0),
                      child: FilterChip(
                        label: Text('All (${state.products.length})'),
                        selected: _selectedCategoryId == null,
                        onSelected: (selected) {
                          setState(() {
                            _selectedCategoryId = null;
                          });
                        },
                        selectedColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.3),
                        checkmarkColor: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                    // Category chips
                    ...state.categories.map((category) {
                      final productCount = state.products.where((p) => p.categoryId == category.id).length;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8.0),
                        child: FilterChip(
                          label: Text('${category.name} ($productCount)'),
                          selected: _selectedCategoryId == category.id,
                          onSelected: (selected) {
                            setState(() {
                              _selectedCategoryId = selected ? category.id : null;
                            });
                          },
                          selectedColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.3),
                          checkmarkColor: Theme.of(context).colorScheme.primary,
                        ),
                      );
                    }),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 8),
          // Products list
          Expanded(
            child: BlocBuilder<DataBloc, DataState>(
              builder: (context, state) {
                if (state.products.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.inventory_2_outlined, size: 80, color: Colors.grey[700]),
                        const SizedBox(height: 16),
                        Text(
                          'No products yet',
                          style: TextStyle(fontSize: 20, color: Colors.grey[600]),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Tap + to add your first product',
                          style: TextStyle(fontSize: 14, color: Colors.grey[700]),
                        ),
                      ],
                    ),
                  );
                }
                
                // Filter products based on search query and selected category
                final filteredProducts = state.products.where((product) {
                  final matchesSearch = product.name.toLowerCase().contains(_searchQuery);
                  final matchesCategory = _selectedCategoryId == null || product.categoryId == _selectedCategoryId;
                  return matchesSearch && matchesCategory;
                }).toList();
                
                if (filteredProducts.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.search_off, size: 80, color: Colors.grey[700]),
                        const SizedBox(height: 16),
                        Text(
                          'No products found',
                          style: TextStyle(fontSize: 20, color: Colors.grey[600]),
                        ),
                      ],
                    ),
                  );
                }
                
                return GridView.builder(
                  padding: const EdgeInsets.only(bottom: 24),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 320,
                    mainAxisSpacing: 16,
                    crossAxisSpacing: 16,
                    mainAxisExtent: 450,
                  ),
                  itemCount: filteredProducts.length,
                  itemBuilder: (context, index) => _buildProductCard(context, filteredProducts[index]),
                );
              },
            ),
          ),
        ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add),
        label: const Text('Add Product'),
        onPressed: () {
          Navigator.push(context, MaterialPageRoute(builder: (_) => const ProductDetailPage()));
        },
      ),
    );
  }

  Widget _buildProductCard(BuildContext context, Product product) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final hasListing = product.listingUrl != null && product.listingUrl!.isNotEmpty;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => ProductDetailPage(product: product)),
          );
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ProductImage(
              url: product.imageUrl,
              width: double.infinity,
              height: 220,
              borderRadius: 0,
              fallbackIcon: Icons.widgets,
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _formatPrices(product, context.read<DataBloc>().state.storePresets),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12.5, color: kMutedText),
                    ),
                    const Spacer(),
                    Text(
                      'Sales ${product.totalSales} • Revenue \$${product.totalRevenue.toStringAsFixed(2)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, color: kMutedText),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: FilledButton.tonalIcon(
                      onPressed: () => _showAddSaleDialog(context, product),
                      icon: Icon(Icons.add_shopping_cart, size: 18, color: primary),
                      label: const Text('Add Sale'),
                    ),
                  ),
                  if (hasListing)
                    IconButton(
                      icon: const Icon(Icons.open_in_new, size: 18),
                      onPressed: () => _launchURL(product.listingUrl),
                      tooltip: 'Open Etsy Listing',
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}


// --- Statistics Page ---
class StatisticsPage extends StatelessWidget {
  const StatisticsPage({super.key});


  Map<String, dynamic> _calculateStatistics(DataState state) {
    if (state.products.isEmpty) {
      return {
        'totalProducts': 0,
        'avgProfit': 0.0,
        'totalPotentialRevenue': 0.0,
        'avgPrice': 0.0,
        'totalVariations': 0,
        'bestProduct': null,
        'worstProduct': null,
        'profitableProducts': 0,
        'totalSales': 0,
        'totalActualRevenue': 0.0,
      };
    }

    double totalRevenue = 0;
    double totalProfit = 0;
    int variationCount = 0;
    Product? bestProduct;
    Product? worstProduct;
    int maxSales = 0;
    int minSales = 999999;
    int profitableProducts = 0;
    int totalSalesCount = 0;
    double totalActualRevenue = 0;

    for (var product in state.products) {
      double productTotalProfit = 0;
      double productTotalRevenue = 0;
      int productVariations = 0;

      // Add sales tracking
      totalSalesCount += product.totalSales;
      totalActualRevenue += product.totalRevenue;

      // Helper to add variation stats
      void addVariation(ProductVariation variation) {
        productTotalRevenue += variation.etsyPrice;
        productTotalProfit += variation.profit;
        variationCount++;
        productVariations++;
      }

      // Process single-color variations (prefer new-style dynamic; fall back to legacy)
      if (product.additionalVariations != null && product.additionalVariations!.isNotEmpty) {
        for (final variation in product.additionalVariations!) {
          if (variation.etsyPrice > 0) addVariation(variation);
        }
      } else {
        if (product.smallVariation.etsyPrice > 0) addVariation(product.smallVariation);
        if (product.mediumVariation.etsyPrice > 0) addVariation(product.mediumVariation);
        if (product.largeVariation.etsyPrice > 0) addVariation(product.largeVariation);
      }

      if (productVariations > 0) {
        totalRevenue += productTotalRevenue;
        totalProfit += productTotalProfit;
        
        double avgProductProfit = productTotalProfit / productVariations;
        if (avgProductProfit > 0) profitableProducts++;
        
        // Use sales as the primary performance metric
        if (product.totalSales >= maxSales) {
          maxSales = product.totalSales;
          bestProduct = product;
        }
        if (product.totalSales <= minSales && product.totalSales > 0) {
          minSales = product.totalSales;
          worstProduct = product;
        }
      }
    }

    return {
      'totalProducts': state.products.length,
      'avgProfit': variationCount > 0 ? totalProfit / variationCount : 0.0,
      'totalPotentialRevenue': totalRevenue,
      'avgPrice': variationCount > 0 ? totalRevenue / variationCount : 0.0,
      'totalVariations': variationCount,
      'bestProduct': bestProduct,
      'worstProduct': worstProduct,
      'profitableProducts': profitableProducts,
      'totalProfit': totalProfit,
      'totalSales': totalSalesCount,
      'totalActualRevenue': totalActualRevenue,
    };
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Statistics Dashboard'),
      ),
      body: BlocBuilder<DataBloc, DataState>(
        builder: (context, state) {
          final stats = _calculateStatistics(state);
          final etsyPreset = state.storePresets.isEmpty
              ? null
              : state.storePresets.firstWhere(
                  (preset) => preset.id == StorePreset.etsyId,
                  orElse: () => state.storePresets.first,
                );
          
          if (state.products.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.analytics_outlined, size: 80, color: Colors.grey[700]),
                  const SizedBox(height: 16),
                  Text(
                    'No data yet',
                    style: TextStyle(fontSize: 20, color: Colors.grey[600]),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Add products to see statistics',
                    style: TextStyle(fontSize: 14, color: Colors.grey[700]),
                  ),
                ],
              ),
            );
          }

          return SingleChildScrollView(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Overview Cards
                Text(
                  'Overview',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                MosaicGrid(
                  maxColumns: 3,
                  minColumnWidth: 150,
                  spacing: 12,
                  children: [
                    _StatCard(
                      icon: Icons.inventory_2,
                      label: 'Products',
                      value: '${stats['totalProducts']}',
                      color: const Color(0xFF00BFA5),
                    ),
                    _StatCard(
                      icon: Icons.style,
                      label: 'Variations',
                      value: '${stats['totalVariations']}',
                      color: const Color(0xFF64FFDA),
                    ),
                    _StatCard(
                      icon: Icons.trending_up,
                      label: 'Profitable',
                      value: '${stats['profitableProducts']}',
                      color: Colors.green,
                    ),
                    _StatCard(
                      icon: Icons.attach_money,
                      label: 'Avg Price',
                      value: '\$${stats['avgPrice'].toStringAsFixed(2)}',
                      color: Colors.amber,
                    ),
                    _StatCard(
                      icon: Icons.shopping_cart,
                      label: 'Total Sales',
                      value: '${stats['totalSales']}',
                      color: Colors.purple,
                    ),
                    _StatCard(
                      icon: Icons.paid,
                      label: 'Revenue',
                      value: '\$${stats['totalActualRevenue'].toStringAsFixed(2)}',
                      color: Colors.blue,
                    ),
                  ],
                ),
                
                const SizedBox(height: 24),
                
                MosaicGrid(children: [
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                // Financial Overview
                Text(
                  'Financial Overview',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20.0),
                    child: Column(
                      children: [
                        _FinancialRow(
                          label: 'Total Potential Revenue',
                          value: '\$${stats['totalPotentialRevenue'].toStringAsFixed(2)}',
                          icon: Icons.show_chart,
                          color: const Color(0xFF00BFA5),
                        ),
                        const Divider(height: 24),
                        _FinancialRow(
                          label: 'Total Profit',
                          value: '\$${stats['totalProfit'].toStringAsFixed(2)}',
                          icon: Icons.account_balance_wallet,
                          color: Colors.green,
                        ),
                        const Divider(height: 24),
                        _FinancialRow(
                          label: 'Avg Profit per Variation',
                          value: '\$${stats['avgProfit'].toStringAsFixed(2)}',
                          icon: Icons.savings,
                          color: Colors.amber,
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 24),

                ]),
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                // Best & Worst Products
                Text(
                  'Product Performance',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                if (stats['bestProduct'] != null)
                  Card(
                    child: ListTile(
                      leading: const CircleAvatar(
                        backgroundColor: Colors.green,
                        child: Icon(Icons.star, color: Colors.white),
                      ),
                      title: const Text('Best Performer (Most Sales)'),
                      subtitle: Text('${stats['bestProduct'].name}\n${stats['bestProduct'].totalSales} sales • \$${stats['bestProduct'].totalRevenue.toStringAsFixed(2)} revenue'),
                      isThreeLine: true,
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => ProductDetailPage(product: stats['bestProduct']),
                          ),
                        );
                      },
                    ),
                  ),
                const SizedBox(height: 8),
                if (stats['worstProduct'] != null && stats['worstProduct'] != stats['bestProduct'])
                  Card(
                    child: ListTile(
                      leading: const CircleAvatar(
                        backgroundColor: Colors.orange,
                        child: Icon(Icons.trending_down, color: Colors.white),
                      ),
                      title: const Text('Needs Attention (Low Sales)'),
                      subtitle: Text('${stats['worstProduct'].name}\n${stats['worstProduct'].totalSales} sales • \$${stats['worstProduct'].totalRevenue.toStringAsFixed(2)} revenue'),
                      isThreeLine: true,
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => ProductDetailPage(product: stats['worstProduct']),
                          ),
                        );
                      },
                    ),
                  ),

                const SizedBox(height: 24),

                ]),
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                // Cost Breakdown
                Text(
                  'Global Settings',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Settings that apply to all categories:',
                          style: TextStyle(fontSize: 13, color: Colors.grey[400]),
                        ),
                        const SizedBox(height: 12),
                        _CostRow('Electricity Cost', '\$${state.settings.electricityCostKwh.toStringAsFixed(2)}/kWh'),
                        _CostRow('Hourly Wage', '\$${state.settings.hourlyWage.toStringAsFixed(2)}/hr'),
                        _CostRow('Fleet Average Power', '${fleetAverageWatts(state.printers).toStringAsFixed(0)} W'),
                        _CostRow('Fleet Average Wear', '\$${fleetAverageWear(state.printers).toStringAsFixed(2)}/hr'),
                        _CostRow('Printers', '${state.printers.length}'),
                        if (etsyPreset != null) ...[
                          const Divider(height: 24),
                          Text(
                            '${etsyPreset.name} store preset:',
                            style: TextStyle(fontSize: 13, color: Colors.grey[400]),
                          ),
                          const SizedBox(height: 8),
                          _CostRow(
                            'Item + payment fees',
                            '${(etsyPreset.itemTxPct + etsyPreset.payProcPct).toStringAsFixed(1)}% + \$${etsyPreset.payProcFixed.toStringAsFixed(2)}',
                          ),
                          _CostRow(
                            'Offsite ads',
                            '${etsyPreset.offsiteAdsPct.toStringAsFixed(1)}% when enabled on the product',
                          ),
                          _CostRow(
                            'Etsy Plus',
                            etsyPreset.etsyPlusEnabled
                                ? '\$${etsyPreset.etsyPlusPerOrder.toStringAsFixed(2)}/order'
                                : 'Off',
                          ),
                          _CostRow(
                            'Free shipping',
                            etsyPreset.freeShippingEnabled
                                ? 'At \$${etsyPreset.freeShippingThreshold.toStringAsFixed(0)}+'
                                : 'Off',
                          ),
                        ],
                        const Divider(height: 24),
                        Text(
                          'Category-specific settings (${state.categories.length} categories):',
                          style: TextStyle(fontSize: 13, color: Colors.grey[400]),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Filament, labor minutes, license, reprint buffer, shipping, and profit vary by category',
                          style: TextStyle(fontSize: 12, color: Colors.grey[500], fontStyle: FontStyle.italic),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),

                ]),
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                // Bulk Pricing Tool
                Text(
                  'Quick Tools',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  child: InkWell(
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const BulkDiscountCalculator()),
                      );
                    },
                    borderRadius: BorderRadius.circular(16),
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Row(
                        children: [
                          CircleAvatar(
                            backgroundColor: Colors.purple.withValues(alpha: 0.2),
                            child: const Icon(Icons.calculate, color: Colors.purple),
                          ),
                          const SizedBox(width: 16),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Bulk Discount Calculator',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                SizedBox(height: 4),
                                Text(
                                  'Calculate prices for bulk orders',
                                  style: TextStyle(fontSize: 12, color: Colors.grey),
                                ),
                              ],
                            ),
                          ),
                          const Icon(Icons.chevron_right),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Card(
                  child: InkWell(
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const ProfitMarginAnalyzer()),
                      );
                    },
                    borderRadius: BorderRadius.circular(16),
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Row(
                        children: [
                          CircleAvatar(
                            backgroundColor: Colors.blue.withValues(alpha: 0.2),
                            child: const Icon(Icons.timeline, color: Colors.blue),
                          ),
                          const SizedBox(width: 16),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Profit Margin Analyzer',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                SizedBox(height: 4),
                                Text(
                                  'Compare margins across products',
                                  style: TextStyle(fontSize: 12, color: Colors.grey),
                                ),
                              ],
                            ),
                          ),
                          const Icon(Icons.chevron_right),
                        ],
                      ),
                    ),
                  ),
                ),
                ]),
                ]),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;

  const _StatCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 32),
            const SizedBox(height: 12),
            Text(
              value,
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: Colors.grey[400],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FinancialRow extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  const _FinancialRow({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.2),
          child: Icon(icon, color: color, size: 20),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Text(
            label,
            style: const TextStyle(fontSize: 14),
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
      ],
    );
  }
}

class _CostRow extends StatelessWidget {
  final String label;
  final String value;

  const _CostRow(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 14)),
          Text(
            value,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
        ],
      ),
    );
  }
}

// --- Bulk Discount Calculator Tool ---
class BulkDiscountCalculator extends StatefulWidget {
  const BulkDiscountCalculator({super.key});

  @override
  _BulkDiscountCalculatorState createState() => _BulkDiscountCalculatorState();
}

class _BulkDiscountCalculatorState extends State<BulkDiscountCalculator> {
  final _quantityController = TextEditingController(text: '1');
  final _priceController = TextEditingController(text: '0');
  final _discountController = TextEditingController(text: '0');
  
  double _totalOriginal = 0;
  double _totalWithDiscount = 0;
  double _savings = 0;
  double _pricePerUnit = 0;

  @override
  void dispose() {
    _quantityController.dispose();
    _priceController.dispose();
    _discountController.dispose();
    super.dispose();
  }

  void _calculate() {
    final quantity = int.tryParse(_quantityController.text) ?? 0;
    final price = double.tryParse(_priceController.text) ?? 0;
    final discount = double.tryParse(_discountController.text) ?? 0;

    if (quantity > 0 && price > 0) {
      setState(() {
        _totalOriginal = quantity * price;
        _totalWithDiscount = _totalOriginal * (1 - discount / 100);
        _savings = _totalOriginal - _totalWithDiscount;
        _pricePerUnit = _totalWithDiscount / quantity;
      });
    }
  }

  Widget _buildTextField(TextEditingController controller, String label, {String? suffix}) {
    return TextField(
      controller: controller,
      decoration: InputDecoration(
        labelText: label,
        suffixText: suffix,
      ),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      onChanged: (_) => _calculate(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Bulk Discount Calculator'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.shopping_cart, color: Theme.of(context).colorScheme.primary),
                        const SizedBox(width: 12),
                        const Text(
                          'Order Details',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    _buildTextField(_quantityController, 'Quantity', suffix: 'items'),
                    const SizedBox(height: 16),
                    _buildTextField(_priceController, 'Price per Item', suffix: '\$'),
                    const SizedBox(height: 16),
                    _buildTextField(_discountController, 'Bulk Discount', suffix: '%'),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            if (_totalOriginal > 0) ...[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.receipt, color: Theme.of(context).colorScheme.primary),
                          const SizedBox(width: 12),
                          const Text(
                            'Pricing Breakdown',
                            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                      const Divider(height: 24),
                      _BulkPriceRow(
                        'Original Total',
                        '\$${_totalOriginal.toStringAsFixed(2)}',
                        Colors.grey,
                      ),
                      const SizedBox(height: 12),
                      _BulkPriceRow(
                        'Discount Savings',
                        '-\$${_savings.toStringAsFixed(2)}',
                        Colors.orange,
                      ),
                      const Divider(height: 24),
                      _BulkPriceRow(
                        'Total with Discount',
                        '\$${_totalWithDiscount.toStringAsFixed(2)}',
                        const Color(0xFF00BFA5),
                      ),
                      const SizedBox(height: 12),
                      _BulkPriceRow(
                        'Price per Unit',
                        '\$${_pricePerUnit.toStringAsFixed(2)}',
                        Colors.tealAccent,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Card(
                color: Colors.purple.withValues(alpha: 0.1),
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Row(
                    children: [
                      const Icon(Icons.lightbulb, color: Colors.purple),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Tip: Common bulk discounts are 10% for 5+ items, 15% for 10+ items, and 20% for 20+ items.',
                          style: TextStyle(fontSize: 13, color: Colors.grey[300]),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _BulkPriceRow extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _BulkPriceRow(this.label, this.value, this.color);

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 15),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
      ],
    );
  }
}

// --- Profit Margin Analyzer Tool ---
class ProfitMarginAnalyzer extends StatelessWidget {
  const ProfitMarginAnalyzer({super.key});

  List<Map<String, dynamic>> _analyzeProducts(List<Product> products) {
    List<Map<String, dynamic>> analysis = [];
    
    for (var product in products) {
      // Use dynamic variations if available; fall back to legacy S/M/L
      if (product.additionalVariations != null &&
          product.additionalVariationNames != null &&
          product.additionalVariations!.isNotEmpty) {
        final names = product.additionalVariationNames!;
        final vars = product.additionalVariations!;
        for (int i = 0; i < vars.length && i < names.length; i++) {
          final variation = vars[i];
          if (variation.etsyPrice > 0) {
            final marginPercent = (variation.profit / variation.etsyPrice) * 100;
            analysis.add({
              'product': product,
              'size': names[i],
              'price': variation.etsyPrice,
              'profit': variation.profit,
              'marginPercent': marginPercent,
              'cost': variation.etsyPrice - variation.profit,
            });
          }
        }
      } else {
        final legacyVariations = [
          {'size': 'Small', 'variation': product.smallVariation},
          {'size': 'Medium', 'variation': product.mediumVariation},
          {'size': 'Large', 'variation': product.largeVariation},
        ];
        for (var v in legacyVariations) {
          final variation = v['variation'] as ProductVariation;
          if (variation.etsyPrice > 0) {
            final marginPercent = (variation.profit / variation.etsyPrice) * 100;
            analysis.add({
              'product': product,
              'size': v['size'],
              'price': variation.etsyPrice,
              'profit': variation.profit,
              'marginPercent': marginPercent,
              'cost': variation.etsyPrice - variation.profit,
            });
          }
        }
      }
    }
    
    // Sort by margin percentage, highest first
    analysis.sort((a, b) => b['marginPercent'].compareTo(a['marginPercent']));
    return analysis;
  }

  Color _getMarginColor(double marginPercent) {
    if (marginPercent >= 40) return Colors.green;
    if (marginPercent >= 30) return Colors.lightGreen;
    if (marginPercent >= 20) return Colors.orange;
    return Colors.red;
  }

  String _getMarginRating(double marginPercent) {
    if (marginPercent >= 40) return 'Excellent';
    if (marginPercent >= 30) return 'Good';
    if (marginPercent >= 20) return 'Fair';
    return 'Low';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Profit Margin Analyzer'),
      ),
      body: BlocBuilder<DataBloc, DataState>(
        builder: (context, state) {
          if (state.products.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.timeline, size: 80, color: Colors.grey[700]),
                  const SizedBox(height: 16),
                  Text(
                    'No products to analyze',
                    style: TextStyle(fontSize: 20, color: Colors.grey[600]),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Add products to see margin analysis',
                    style: TextStyle(fontSize: 14, color: Colors.grey[700]),
                  ),
                ],
              ),
            );
          }

          final analysis = _analyzeProducts(state.products);
          
          if (analysis.isEmpty) {
            return const Center(
              child: Text('No priced variations to analyze'),
            );
          }

          return SingleChildScrollView(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Card(
                  color: Colors.blue.withValues(alpha: 0.1),
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Row(
                      children: [
                        const Icon(Icons.info_outline, color: Colors.blue),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Profit margin = (Profit / Price) × 100%\nHigher margins mean better profitability.',
                            style: TextStyle(fontSize: 13, color: Colors.grey[300]),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  'All Products by Margin',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                ...analysis.map((item) {
                  final product = item['product'] as Product;
                  final marginPercent = item['marginPercent'] as double;
                  final color = _getMarginColor(marginPercent);
                  final rating = _getMarginRating(marginPercent);
                  
                  return Card(
                    margin: const EdgeInsets.only(bottom: 12),
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      product.name,
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '${item['size']} variation',
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: Colors.grey[400],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: color.withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  rating,
                                  style: TextStyle(
                                    color: color,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: _MarginDetailColumn(
                                  'Price',
                                  '\$${item['price'].toStringAsFixed(2)}',
                                  Colors.grey,
                                ),
                              ),
                              Expanded(
                                child: _MarginDetailColumn(
                                  'Cost',
                                  '\$${item['cost'].toStringAsFixed(2)}',
                                  Colors.orange,
                                ),
                              ),
                              Expanded(
                                child: _MarginDetailColumn(
                                  'Profit',
                                  '\$${item['profit'].toStringAsFixed(2)}',
                                  Colors.green,
                                ),
                              ),
                              Expanded(
                                child: _MarginDetailColumn(
                                  'Margin',
                                  '${marginPercent.toStringAsFixed(1)}%',
                                  color,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                }),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _MarginDetailColumn extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _MarginDetailColumn(this.label, this.value, this.color);

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: Colors.grey[500],
          ),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
      ],
    );
  }
}

// --- Settings Page ---
class _PrinterDraft {
  final String id;
  final TextEditingController name;
  final TextEditingController watts;
  final TextEditingController wear;

  _PrinterDraft.fromPrinter(Printer printer)
      : id = printer.id,
        name = TextEditingController(text: printer.name),
        watts = TextEditingController(text: _trimNumber(printer.watts)),
        wear = TextEditingController(text: _trimNumber(printer.wearPerHour));

  _PrinterDraft.create()
      : id = const Uuid().v4(),
        name = TextEditingController(text: 'New Printer'),
        watts = TextEditingController(text: '200'),
        wear = TextEditingController(text: '0.35');

  Printer toPrinter() => Printer(
        id: id,
        name: name.text.trim().isEmpty ? 'Printer' : name.text.trim(),
        watts: double.tryParse(watts.text) ?? 0,
        wearPerHour: double.tryParse(wear.text) ?? 0.35,
      );

  void dispose() {
    name.dispose();
    watts.dispose();
    wear.dispose();
  }
}

class _StoreDraft {
  final String id;
  final TextEditingController name;
  final TextEditingController listingFee;
  final TextEditingController itemTxPct;
  final TextEditingController shipTxPct;
  final TextEditingController payProcPct;
  final TextEditingController payProcFixed;
  final TextEditingController offsiteAdsPct;
  final TextEditingController etsyPlusMonthly;
  final TextEditingController dailyOrders;
  final TextEditingController freeShippingThreshold;
  final TextEditingController freeShippingBakeIn;
  final TextEditingController returnRatePct;
  bool etsyPlusEnabled;
  bool freeShippingEnabled;
  String priceRounding;

  _StoreDraft.fromPreset(StorePreset preset)
      : id = preset.id,
        name = TextEditingController(text: preset.name),
        listingFee = TextEditingController(text: _trimNumber(preset.listingFee)),
        itemTxPct = TextEditingController(text: _trimNumber(preset.itemTxPct)),
        shipTxPct = TextEditingController(text: _trimNumber(preset.shipTxPct)),
        payProcPct = TextEditingController(text: _trimNumber(preset.payProcPct)),
        payProcFixed = TextEditingController(text: _trimNumber(preset.payProcFixed)),
        offsiteAdsPct = TextEditingController(text: _trimNumber(preset.offsiteAdsPct)),
        etsyPlusMonthly = TextEditingController(text: _trimNumber(preset.etsyPlusMonthly)),
        dailyOrders = TextEditingController(text: _trimNumber(preset.dailyOrders)),
        freeShippingThreshold = TextEditingController(text: _trimNumber(preset.freeShippingThreshold)),
        freeShippingBakeIn = TextEditingController(
            text: preset.freeShippingBakeIn == null ? '' : _trimNumber(preset.freeShippingBakeIn!)),
        returnRatePct = TextEditingController(text: _trimNumber(preset.returnRatePct)),
        etsyPlusEnabled = preset.etsyPlusEnabled,
        freeShippingEnabled = preset.freeShippingEnabled,
        priceRounding = preset.priceRounding;

  _StoreDraft.create() : this.fromPreset(StorePreset(id: const Uuid().v4(), name: 'New Store'));

  StorePreset toPreset() => StorePreset(
        id: id,
        name: name.text.trim().isEmpty ? 'Store' : name.text.trim(),
        listingFee: double.tryParse(listingFee.text) ?? 0.20,
        itemTxPct: double.tryParse(itemTxPct.text) ?? 6.5,
        shipTxPct: double.tryParse(shipTxPct.text) ?? 6.5,
        payProcPct: double.tryParse(payProcPct.text) ?? 3,
        payProcFixed: double.tryParse(payProcFixed.text) ?? 0.25,
        offsiteAdsPct: double.tryParse(offsiteAdsPct.text) ?? 3,
        etsyPlusEnabled: etsyPlusEnabled,
        etsyPlusMonthly: double.tryParse(etsyPlusMonthly.text) ?? 10,
        dailyOrders: double.tryParse(dailyOrders.text) ?? 3,
        freeShippingEnabled: freeShippingEnabled,
        freeShippingThreshold: double.tryParse(freeShippingThreshold.text) ?? 35,
        freeShippingBakeIn: double.tryParse(freeShippingBakeIn.text.trim()),
        returnRatePct: double.tryParse(returnRatePct.text) ?? 3,
        priceRounding: priceRounding,
      );

  void dispose() {
    for (final controller in [
      name, listingFee, itemTxPct, shipTxPct, payProcPct, payProcFixed, offsiteAdsPct,
      etsyPlusMonthly, dailyOrders, freeShippingThreshold, freeShippingBakeIn, returnRatePct,
    ]) {
      controller.dispose();
    }
  }
}

String _trimNumber(double value) {
  if (value == value.roundToDouble()) return value.toStringAsFixed(value.truncateToDouble() == value ? 0 : 2);
  final text = value.toStringAsFixed(4);
  return text.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
}

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  _SettingsPageState createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final _formKey = GlobalKey<FormState>();
  final Map<String, TextEditingController> _controllers = {
    'electricityCostKwh': TextEditingController(),
    'hourlyWage': TextEditingController(),
  };
  final List<_PrinterDraft> _printers = [];
  final List<_StoreDraft> _stores = [];
  bool _formsReady = false;
  String? _loadedSignature;
  String? _pendingSignature;

  String _pricingSignature(DataState state) => jsonEncode({
        'settings': state.settings.toJson(),
        'printers': state.printers.map((printer) => printer.toJson()).toList(),
        'stores': state.storePresets.map((preset) => preset.toJson()).toList(),
      });

  void _applySync(DataState state, String signature) {
    final oldPrinters = List<_PrinterDraft>.of(_printers);
    final oldStores = List<_StoreDraft>.of(_stores);
    _loadedSignature = signature;
    _pendingSignature = signature;
    _formsReady = true;
    _controllers['electricityCostKwh']!.text = _trimNumber(state.settings.electricityCostKwh);
    _controllers['hourlyWage']!.text = _trimNumber(state.settings.hourlyWage);
    _printers
      ..clear()
      ..addAll(state.printers.map(_PrinterDraft.fromPrinter));
    _stores
      ..clear()
      ..addAll(state.storePresets.map(_StoreDraft.fromPreset));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final printer in oldPrinters) {
        printer.dispose();
      }
      for (final store in oldStores) {
        store.dispose();
      }
    });
  }

  void _scheduleSync(DataState state) {
    if (state.categories.isEmpty) return;
    final signature = _pricingSignature(state);
    if (signature == _loadedSignature || signature == _pendingSignature) return;
    _pendingSignature = signature;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final latest = context.read<DataBloc>().state;
      if (latest.categories.isEmpty) return;
      final latestSignature = _pricingSignature(latest);
      if (latestSignature == _loadedSignature) return;
      setState(() => _applySync(latest, latestSignature));
    });
  }
  
  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    for (final printer in _printers) {
      printer.dispose();
    }
    for (final store in _stores) {
      store.dispose();
    }
    super.dispose();
  }

  void _saveSettings() {
    if (!_formsReady) return;
    if (_formKey.currentState!.validate()) {
      final newSettings = Settings.defaults()
        ..electricityCostKwh = double.parse(_controllers['electricityCostKwh']!.text)
        ..hourlyWage = double.parse(_controllers['hourlyWage']!.text);
      context.read<DataBloc>().add(SaveGlobalPricing(
        settings: newSettings,
        printers: _printers.map((printer) => printer.toPrinter()).toList(),
        storePresets: _stores.map((store) => store.toPreset()).toList(),
      ));
      
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pricing settings saved and products recalculated'), backgroundColor: Colors.green),
      );
    }
  }
  
  void _showAddCategoryDialog() {
    final nameController = TextEditingController();
    
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Category'),
        content: TextField(
          controller: nameController,
          decoration: const InputDecoration(
            labelText: 'Category Name',
            hintText: 'e.g., Resin Models, Miniatures',
          ),
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              if (nameController.text.trim().isNotEmpty) {
                final newCategory = Category(
                  id: const Uuid().v4(),
                  name: nameController.text.trim(),
                );
                context.read<DataBloc>().add(AddCategory(newCategory));
                Navigator.of(ctx).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Category "${newCategory.name}" added!'),
                    backgroundColor: Colors.green,
                  ),
                );
              }
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }
  
  void _editCategory(Category category) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CategoryEditPage(category: category),
      ),
    );
  }

  Future<void> _backupData() async {
    final dataState = context.read<DataBloc>().state;
    final jsonString = encodeBackupData(dataState);
    final bytes = utf8.encode(jsonString);
    final timestamp = DateFormat('yyyy-MM-dd_HH-mm').format(DateTime.now());
    final fileName = 'etsy_pricing_backup_$timestamp.json';

    // Use FileSaver for all platforms. This provides a reliable "Save As..."
    // dialog on desktop browsers and works on mobile too.
    await FileSaver.instance.saveFile(name: fileName, bytes: bytes, ext: 'json', mimeType: MimeType.json);
    
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Backup file is saving!'), backgroundColor: Colors.blue));
    }
  }
  
  Future<void> _restoreData() async {
      FilePickerResult? result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json'],
      );

      if (result != null) {
        final fileBytes = result.files.single.bytes;
        if (fileBytes != null) {
          final jsonString = utf8.decode(fileBytes);
          context.read<DataBloc>().add(RestoreData(jsonString));
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Data restored successfully!'), backgroundColor: Colors.green));
        }
      }
  }

  Future<void> _importSalesFromCSV() async {
    FilePickerResult? result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['csv'],
    );

    if (result != null) {
      final fileBytes = result.files.single.bytes;
      if (fileBytes != null) {
        try {
          final csvString = utf8.decode(fileBytes);
          final lines = csvString.split('\n');
          
          // Skip header row
          final dataLines = lines.skip(1).where((line) => line.trim().isNotEmpty);
          
          // Map to track sales by product name
          final salesMap = <String, Map<String, dynamic>>{};
          
          for (var line in dataLines) {
            // Simple CSV parsing (handles basic cases)
            final fields = _parseCSVLine(line);
            if (fields.length >= 12) {
              final itemName = fields[1].replaceAll('"', '').trim();
              final quantity = int.tryParse(fields[3]) ?? 1;
              final price = double.tryParse(fields[4]) ?? 0.0;
              final itemTotal = double.tryParse(fields[11]) ?? 0.0;
              
              // Aggregate by product name
              if (!salesMap.containsKey(itemName)) {
                salesMap[itemName] = {'count': 0, 'revenue': 0.0};
              }
              salesMap[itemName]!['count'] = (salesMap[itemName]!['count'] as int) + quantity;
              salesMap[itemName]!['revenue'] = (salesMap[itemName]!['revenue'] as double) + itemTotal;
            }
          }
          
          // Match products and update sales
          final products = context.read<DataBloc>().state.products;
          int matchedCount = 0;
          
          for (var product in products) {
            // Try to match product name (fuzzy matching)
            String? matchedName;
            for (var csvName in salesMap.keys) {
              if (_fuzzyMatch(product.name, csvName)) {
                matchedName = csvName;
                break;
              }
            }
            
            if (matchedName != null) {
              final sales = salesMap[matchedName]!;
              product.totalSales = sales['count'] as int;
              product.totalRevenue = sales['revenue'] as double;
              context.read<DataBloc>().add(UpdateProduct(product));
              matchedCount++;
            }
          }
          
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Imported sales for $matchedCount products!'),
                backgroundColor: Colors.green,
              ),
            );
          }
        } catch (e) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Error importing CSV: $e'),
                backgroundColor: Colors.red,
              ),
            );
          }
        }
      }
    }
  }
  
  List<String> _parseCSVLine(String line) {
    List<String> fields = [];
    StringBuffer currentField = StringBuffer();
    bool inQuotes = false;
    
    for (int i = 0; i < line.length; i++) {
      final char = line[i];
      if (char == '"') {
        inQuotes = !inQuotes;
        currentField.write(char);
      } else if (char == ',' && !inQuotes) {
        fields.add(currentField.toString());
        currentField.clear();
      } else {
        currentField.write(char);
      }
    }
    fields.add(currentField.toString());
    return fields;
  }
  
  bool _fuzzyMatch(String productName, String csvName) {
    // Remove common words and compare
    final cleanProduct = productName.toLowerCase()
        .replaceAll('figurine', '')
        .replaceAll('sculpture', '')
        .replaceAll('modern', '')
        .replaceAll('3d print', '')
        .replaceAll(':', '')
        .replaceAll('-', '')
        .replaceAll('the ', '')
        .replaceAll('matte black', 'black')
        .replaceAll('sculpted', '')
        .trim();
    
    final cleanCSV = csvName.toLowerCase()
        .replaceAll('figurine', '')
        .replaceAll('sculpture', '')
        .replaceAll('modern', '')
        .replaceAll('3d print', '')
        .replaceAll(':', '')
        .replaceAll('-', '')
        .replaceAll('the ', '')
        .replaceAll('matte black', 'black')
        .replaceAll('sculpted', '')
        .trim();
    
    // Check if one contains the other or they're similar
    return cleanProduct.contains(cleanCSV) || 
           cleanCSV.contains(cleanProduct) ||
           _levenshteinDistance(cleanProduct, cleanCSV) < 5;
  }
  
  int _levenshteinDistance(String s1, String s2) {
    if (s1.length > s2.length) {
      return _levenshteinDistance(s2, s1);
    }
    
    List<int> costs = List.generate(s2.length + 1, (i) => i);
    
    for (int i = 1; i <= s1.length; i++) {
      int lastCost = i - 1;
      costs[0] = i;
      
      for (int j = 1; j <= s2.length; j++) {
        int newCost = costs[j];
        costs[j] = s1[i - 1] == s2[j - 1]
            ? lastCost
            : 1 + [lastCost, costs[j], costs[j - 1]].reduce((a, b) => a < b ? a : b);
        lastCost = newCost;
      }
    }
    
    return costs[s2.length];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Business Settings')),
      body: BlocBuilder<DataBloc, DataState>(
        builder: (context, state) {
          _scheduleSync(state);
          if (!_formsReady) {
            return const Center(child: CircularProgressIndicator());
          }
          return Form(
            key: _formKey,
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16.0),
              child: Column(children: [
                MosaicGrid(maxColumns: 3, children: [
                // Global Settings Card
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.public, color: Theme.of(context).colorScheme.primary),
                            const SizedBox(width: 12),
                            Text(
                              'Global Settings',
                              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Electricity and hourly wage apply to every product. Store fees live on the store preset.',
                          style: TextStyle(fontSize: 13, color: Colors.grey[400]),
                        ),
                        const SizedBox(height: 16),
                        _buildTextField('electricityCostKwh', 'Electricity Cost (\$/kWh)'),
                        _buildTextField('hourlyWage', 'Hourly Wage (\$/hr)'),
                        const SizedBox(height: 8),
                        Text(
                          'Labor = hourly wage × category labor minutes. Machine cost uses the fleet average below. Reprint buffer, license, and shipping are set per category.',
                          style: TextStyle(fontSize: 12, color: Colors.grey[500], fontStyle: FontStyle.italic),
                        ),
                      ],
                    ),
                  ),
                ),
                _buildPrinterCard(),
                _buildStoreCard(),
                ]),
                const SizedBox(height: 16),
                SizedBox(
                  height: 50,
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    icon: const Icon(Icons.save),
                    label: const Text('Save Pricing Settings', style: TextStyle(fontSize: 16)),
                    onPressed: _saveSettings,
                  ),
                ),
                const SizedBox(height: 30),
                
                MosaicGrid(children: [
                // Categories Section
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.category, color: Theme.of(context).colorScheme.primary),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                'Product Categories',
                                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.add_circle),
                              color: Theme.of(context).colorScheme.primary,
                              onPressed: _showAddCategoryDialog,
                              tooltip: 'Add Category',
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Each category can have different calculation settings',
                          style: TextStyle(fontSize: 13, color: Colors.grey[400]),
                        ),
                        const SizedBox(height: 16),
                        ...state.categories.map((category) {
                          final productCount = state.products.where((p) => p.categoryId == category.id).length;
                          return Card(
                            margin: const EdgeInsets.only(bottom: 8),
                            color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.5),
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.2),
                                child: Icon(
                                  Icons.widgets,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                              ),
                              title: Text(
                                category.name,
                                style: const TextStyle(fontWeight: FontWeight.bold),
                              ),
                              subtitle: Text('$productCount products • Profit: ${category.profitMargin.toStringAsFixed(1)}% of price excluding shipping'),
                              trailing: const Icon(Icons.edit),
                              onTap: () => _editCategory(category),
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
                ),
                
                // Data Management Card
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.storage, color: Theme.of(context).colorScheme.primary),
                            const SizedBox(width: 12),
                            Text(
                              'Data Management',
                              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            icon: const Icon(Icons.backup),
                            label: const Text('Backup Data'),
                            onPressed: _backupData,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.blue,
                              foregroundColor: Colors.white,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            icon: const Icon(Icons.restore),
                            label: const Text('Restore Data'),
                            onPressed: _restoreData,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.orange,
                              foregroundColor: Colors.white,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            icon: const Icon(Icons.file_upload),
                            label: const Text('Import Sales from CSV'),
                            onPressed: _importSalesFromCSV,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.purple,
                              foregroundColor: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                ]),
              ]),
            ),
          );
        },
      ),
    );
  }

  Widget _buildTextField(String key, String label) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6.0),
      child: TextFormField(
        controller: _controllers[key],
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        validator: (value) {
          if (value == null || double.tryParse(value) == null) {
            return 'Please enter a valid number';
          }
          return null;
        },
      ),
    );
  }

  Widget _draftNumber(TextEditingController controller, String label) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6.0),
      child: TextFormField(
        controller: controller,
        decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        validator: (value) {
          final number = double.tryParse(value ?? '');
          if (number == null || !number.isFinite || number < 0) return 'Enter a finite, non-negative number';
          return null;
        },
      ),
    );
  }

  Widget _buildPrinterCard() {
    final drafts = _printers.map((printer) => printer.toPrinter()).toList();
    final avgWatts = fleetAverageWatts(drafts);
    final avgWear = fleetAverageWear(drafts);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.print, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Text('Printer Fleet', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
                ),
                IconButton(
                  tooltip: 'Add printer',
                  onPressed: () => setState(() => _printers.add(_PrinterDraft.create())),
                  icon: const Icon(Icons.add_circle),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Every product uses the fleet average: ${avgWatts.toStringAsFixed(0)} W and \$${avgWear.toStringAsFixed(2)}/hr wear. At least one printer is required.',
              style: TextStyle(fontSize: 13, color: Colors.grey[400]),
            ),
            const SizedBox(height: 12),
            ..._printers.map((printer) => Card(
              margin: const EdgeInsets.only(bottom: 8),
              color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.5),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  children: [
                    TextFormField(
                      controller: printer.name,
                      decoration: const InputDecoration(labelText: 'Printer name', border: OutlineInputBorder()),
                      validator: (value) => (value == null || value.trim().isEmpty) ? 'Name is required' : null,
                    ),
                    _draftNumber(printer.watts, 'Power (W)'),
                    _draftNumber(printer.wear, 'Machine wear (\$/hr)'),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: _printers.length <= 1
                            ? null
                            : () {
                                setState(() => _printers.remove(printer));
                                WidgetsBinding.instance.addPostFrameCallback((_) => printer.dispose());
                              },
                        icon: const Icon(Icons.delete_outline),
                        label: const Text('Remove printer'),
                      ),
                    ),
                  ],
                ),
              ),
            )),
          ],
        ),
      ),
    );
  }

  Widget _buildStoreCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.storefront, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Text('Store Presets', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
                ),
                IconButton(
                  tooltip: 'Add store',
                  onPressed: () => setState(() => _stores.add(_StoreDraft.create())),
                  icon: const Icon(Icons.add_circle),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Final price and final cost are calculated for each store. Lists show every store\'s price. The Etsy and Shopify presets cannot be deleted.',
              style: TextStyle(fontSize: 13, color: Colors.grey[400]),
            ),
            const SizedBox(height: 12),
            ..._stores.map(_buildStoreEditor),
          ],
        ),
      ),
    );
  }

  Widget _buildStoreEditor(_StoreDraft store) {
    final builtIn = store.id == StorePreset.etsyId || store.id == StorePreset.shopifyId;
    final locked = builtIn || _stores.length <= 1;
    final isEtsy = store.id == StorePreset.etsyId;
    final planTitle = isEtsy ? 'Etsy Plus' : 'Monthly plan';
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.5),
      child: ExpansionTile(
        title: Text(store.name.text.isEmpty ? 'Store' : store.name.text, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text(isEtsy
            ? 'Etsy preset'
            : store.id == StorePreset.shopifyId
                ? 'Shopify preset'
                : 'Custom store'),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        children: [
          TextFormField(
            controller: store.name,
            decoration: const InputDecoration(labelText: 'Store name', border: OutlineInputBorder()),
            onChanged: (_) => setState(() {}),
            validator: (value) => (value == null || value.trim().isEmpty) ? 'Name is required' : null,
          ),
          _draftNumber(store.listingFee, 'Listing fee (\$)'),
          _draftNumber(store.itemTxPct, 'Item transaction fee (%)'),
          _draftNumber(store.shipTxPct, 'Shipping transaction fee (%)'),
          Text(
            'Shipping transaction fee is saved, but not charged again when free shipping is baked into the item price.',
            style: TextStyle(fontSize: 12, color: Colors.grey[500], fontStyle: FontStyle.italic),
          ),
          _draftNumber(store.payProcPct, 'Payment processing (%)'),
          _draftNumber(store.payProcFixed, 'Payment processing fixed (\$)'),
          _draftNumber(store.offsiteAdsPct, 'Offsite ads (%)'),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(planTitle),
            subtitle: Text(store.etsyPlusEnabled
                ? 'Per order: \$${store.toPreset().etsyPlusPerOrder.toStringAsFixed(2)}'
                : 'Off'),
            value: store.etsyPlusEnabled,
            onChanged: (value) => setState(() => store.etsyPlusEnabled = value),
          ),
          _draftNumber(store.etsyPlusMonthly, isEtsy ? 'Etsy Plus monthly (\$)' : 'Monthly plan fee (\$)'),
          _draftNumber(store.dailyOrders, 'Orders per day'),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Free shipping guarantee'),
            subtitle: const Text('Bake shipping into the item price at or above the threshold'),
            value: store.freeShippingEnabled,
            onChanged: (value) => setState(() => store.freeShippingEnabled = value),
          ),
          _draftNumber(store.freeShippingThreshold, 'Free shipping threshold (\$)'),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6.0),
            child: TextFormField(
              controller: store.freeShippingBakeIn,
              decoration: const InputDecoration(
                labelText: 'Bake-in shipping (\$, blank = category estimate)',
                border: OutlineInputBorder(),
              ),
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              validator: (value) {
                final text = (value ?? '').trim();
                if (text.isEmpty) return null;
                final number = double.tryParse(text);
                if (number == null || !number.isFinite || number < 0) {
                  return 'Enter a finite, non-negative number';
                }
                return null;
              },
            ),
          ),
          _draftNumber(store.returnRatePct, 'Return allowance (%)'),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: store.priceRounding,
            decoration: const InputDecoration(labelText: 'Price rounding', border: OutlineInputBorder()),
            items: StorePreset.roundingLabels.entries
                .map((entry) => DropdownMenuItem<String>(value: entry.key, child: Text(entry.value)))
                .toList(),
            onChanged: (value) {
              if (value != null) setState(() => store.priceRounding = value);
            },
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: locked
                  ? null
                  : () {
                      setState(() => _stores.remove(store));
                      WidgetsBinding.instance.addPostFrameCallback((_) => store.dispose());
                    },
              icon: const Icon(Icons.delete_outline),
              label: Text(builtIn ? '${store.name.text.isEmpty ? 'Built-in' : store.name.text} preset is required' : 'Remove store'),
            ),
          ),
        ],
      ),
    );
  }
}

// --- Category Edit Page ---
class CategoryEditPage extends StatefulWidget {
  final Category category;
  const CategoryEditPage({super.key, required this.category});

  @override
  _CategoryEditPageState createState() => _CategoryEditPageState();
}

class _CategoryEditPageState extends State<CategoryEditPage> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _nameController;
  late Map<String, TextEditingController> _controllers;
  final List<TextEditingController> _sizeNameControllers = [];

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.category.name);
    _controllers = {
      'filamentCostPerKg': TextEditingController(text: widget.category.filamentCostPerKg.toString()),
      'laborMinutes': TextEditingController(text: widget.category.laborMinutes.toString()),
      'licensePerYear': TextEditingController(text: widget.category.licensePerYear.toString()),
      'licenseUnitsPerYear': TextEditingController(text: widget.category.licenseUnitsPerYear.toString()),
      'reprintBufferPct': TextEditingController(text: widget.category.reprintBufferPct.toString()),
      'shippingCost': TextEditingController(text: widget.category.shippingCost.toString()),
      'profitMargin': TextEditingController(text: widget.category.profitMargin.toString()),
      'smallPriceCap': TextEditingController(text: widget.category.smallPriceCap.toString()),
      'multicolorSmallPriceCap': TextEditingController(text: widget.category.multicolorSmallPriceCap.toString()),
      'multicolorSmallPriceMin': TextEditingController(text: widget.category.multicolorSmallPriceMin.toString()),
    };
    for (final name in widget.category.effectiveSizeNames) {
      _sizeNameControllers.add(TextEditingController(text: name));
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    for (var controller in _controllers.values) {
      controller.dispose();
    }
    for (final c in _sizeNameControllers) {
      c.dispose();
    }
    super.dispose();
  }

  void _saveCategory() {
    if (_formKey.currentState!.validate()) {
      final margin = double.tryParse(_controllers['profitMargin']!.text) ?? 0;
      if (margin < 0 || margin > 80) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Profit must be between 0% and 80% of the final price'), backgroundColor: Colors.red),
        );
        return;
      }
      final sizeNames = _sizeNameControllers
          .map((c) => c.text.trim())
          .where((s) => s.isNotEmpty)
          .toList();

      final updatedCategory = Category(
        id: widget.category.id,
        name: _nameController.text.trim(),
        filamentCostPerKg: double.parse(_controllers['filamentCostPerKg']!.text),
        shippingCost: double.parse(_controllers['shippingCost']!.text),
        profitMargin: double.parse(_controllers['profitMargin']!.text),
        licensePerYear: double.parse(_controllers['licensePerYear']!.text),
        licenseUnitsPerYear: double.parse(_controllers['licenseUnitsPerYear']!.text),
        laborMinutes: double.parse(_controllers['laborMinutes']!.text),
        reprintBufferPct: double.parse(_controllers['reprintBufferPct']!.text),
        smallPriceCap: double.parse(_controllers['smallPriceCap']!.text),
        multicolorSmallPriceCap: double.parse(_controllers['multicolorSmallPriceCap']!.text),
        multicolorSmallPriceMin: double.parse(_controllers['multicolorSmallPriceMin']!.text),
        variationSizeNames: sizeNames.isNotEmpty ? sizeNames : null,
      );
      
      context.read<DataBloc>().add(UpdateCategory(updatedCategory));
      
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Category "${updatedCategory.name}" saved!'),
          backgroundColor: Colors.green,
        ),
      );
      Navigator.pop(context);
    }
  }

  void _deleteCategory() {
    final productCount = context.read<DataBloc>().state.products.where((p) => p.categoryId == widget.category.id).length;
    
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Category'),
        content: Text(
          productCount > 0
              ? 'This category has $productCount products. They will be moved to the first remaining category. Continue?'
              : 'Are you sure you want to delete this category?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              context.read<DataBloc>().add(DeleteCategory(widget.category.id));
              Navigator.of(ctx).pop();
              Navigator.of(context).pop();
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Category deleted'),
                  backgroundColor: Colors.orange,
                ),
              );
            },
            child: const Text('Delete', style: TextStyle(color: Colors.redAccent)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final canDelete = context.read<DataBloc>().state.categories.length > 1;
    
    return Scaffold(
      appBar: AppBar(
        title: const Text('Edit Category'),
        actions: [
          if (canDelete)
            IconButton(
              icon: const Icon(Icons.delete),
              onPressed: _deleteCategory,
              tooltip: 'Delete Category',
            ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16.0),
          child: Column(children: [
            MosaicGrid(children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.info_outline, color: Theme.of(context).colorScheme.primary),
                        const SizedBox(width: 12),
                        Text(
                          'Category Information',
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _nameController,
                      decoration: const InputDecoration(
                        labelText: 'Category Name',
                        border: OutlineInputBorder(),
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Please enter a category name';
                        }
                        return null;
                      },
                    ),
                  ],
                ),
              ),
            ),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.calculate, color: Theme.of(context).colorScheme.primary),
                        const SizedBox(width: 12),
                        Text(
                          'Calculation Settings',
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'These settings are specific to this category',
                      style: TextStyle(fontSize: 13, color: Colors.grey[400]),
                    ),
                    const SizedBox(height: 16),
                    _buildTextField('filamentCostPerKg', 'Filament Cost (\$/kg)'),
                    _buildTextField('laborMinutes', 'Labor Time per Variation (minutes)'),
                    _buildTextField('licensePerYear', 'License Cost (\$/yr)'),
                    _buildTextField('licenseUnitsPerYear', 'Models Sold per Year'),
                    _buildTextField('reprintBufferPct', 'Reprint Buffer (%)'),
                    _buildTextField('shippingCost', 'Shipping & Packaging (\$)'),
                    _buildTextField('profitMargin', 'Profit (% of price excluding shipping, 0–80)'),
                  ],
                ),
              ),
            ),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.straighten, color: Theme.of(context).colorScheme.primary),
                        const SizedBox(width: 12),
                        Text(
                          'Variations',
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Define the variations for products in this category. Drag to reorder. All variations are optional per product.',
                      style: TextStyle(fontSize: 13, color: Colors.grey[400]),
                    ),
                    const SizedBox(height: 12),
                    if (_sizeNameControllers.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8.0),
                        child: Text(
                          'No variations defined. Tap "Add Variation" to add one.',
                          style: TextStyle(color: Colors.grey[500], fontStyle: FontStyle.italic),
                        ),
                      ),
                    if (_sizeNameControllers.isNotEmpty)
                      ReorderableListView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        onReorder: (oldIndex, newIndex) {
                          setState(() {
                            if (newIndex > oldIndex) newIndex--;
                            final ctrl = _sizeNameControllers.removeAt(oldIndex);
                            _sizeNameControllers.insert(newIndex, ctrl);
                          });
                        },
                        itemCount: _sizeNameControllers.length,
                        itemBuilder: (context, index) {
                          return Row(
                            key: ValueKey('size_$index'),
                            children: [
                              ReorderableDragStartListener(
                                index: index,
                                child: const Padding(
                                  padding: EdgeInsets.symmetric(horizontal: 8.0),
                                  child: Icon(Icons.drag_handle, color: Colors.grey),
                                ),
                              ),
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 4.0),
                                  child: TextFormField(
                                    controller: _sizeNameControllers[index],
                                    decoration: InputDecoration(
                                      labelText: 'Variation ${index + 1} Name',
                                      border: const OutlineInputBorder(),
                                      isDense: true,
                                    ),
                                    validator: (value) {
                                      if (value == null || value.trim().isEmpty) {
                                        return 'Variation name cannot be empty';
                                      }
                                      return null;
                                    },
                                  ),
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline, color: Colors.red),
                                onPressed: () {
                                  setState(() {
                                    _sizeNameControllers[index].dispose();
                                    _sizeNameControllers.removeAt(index);
                                  });
                                },
                                tooltip: 'Remove variation',
                              ),
                            ],
                          );
                        },
                      ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.add),
                      label: const Text('Add Variation'),
                      onPressed: () {
                        setState(() {
                          _sizeNameControllers.add(TextEditingController(
                            text: 'Variation ${_sizeNameControllers.length + 1}',
                          ));
                        });
                      },
                    ),
                  ],
                ),
              ),
            ),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.space_bar, color: Theme.of(context).colorScheme.primary),
                        const SizedBox(width: 12),
                        Text(
                          'Price Cap',
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Limits on the first variation price. Set to 0 to disable.',
                      style: TextStyle(fontSize: 13, color: Colors.grey[400]),
                    ),
                    const SizedBox(height: 16),
                    _buildTextField('smallPriceCap', 'First Variation Price Cap (\$)'),
                    _buildTextField('multicolorSmallPriceCap', 'Multicolor First Variation Cap (\$)'),
                    _buildTextField('multicolorSmallPriceMin', 'Multicolor First Variation Minimum (\$)'),
                  ],
                ),
              ),
            ),
            ]),
            const SizedBox(height: 20),
            SizedBox(
              height: 50,
              width: double.infinity,
              child: ElevatedButton.icon(
                icon: const Icon(Icons.save),
                label: const Text('Save Category', style: TextStyle(fontSize: 16)),
                onPressed: _saveCategory,
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _buildTextField(String key, String label) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6.0),
      child: TextFormField(
        controller: _controllers[key],
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        validator: (value) {
          if (value == null || double.tryParse(value) == null) {
            return 'Please enter a valid number';
          }
          return null;
        },
      ),
    );
  }
}

// --- Product Detail/Add/Edit Page ---
class ProductDetailPage extends StatefulWidget {
  final Product? product;
  const ProductDetailPage({super.key, this.product});

  @override
  _ProductDetailPageState createState() => _ProductDetailPageState();
}

class _ProductDetailPageState extends State<ProductDetailPage> with TickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  TabController? _tabController;
  
  late TextEditingController _nameController, _imageUrlController, _listingUrlController;

  // Dynamic variation controllers — indexed to match _currentSizeNames
  final List<TextEditingController> _sizeDayControllers = [];
  final List<TextEditingController> _sizeHourControllers = [];
  final List<TextEditingController> _sizeGramControllers = [];
  List<String> _currentSizeNames = [];
  
  late String _selectedCategoryId;
  late TextEditingController _passThroughController;
  bool _runOffsiteAds = false;
  bool _variationFieldsReady = false;
  Map<String, VariationBreakdown> _breakdowns = {};
  Product? _savedProduct;
  late String _savedFormSnapshot;
  bool _confirmingExit = false;

  bool get _isEditing => _savedProduct != null;

  String _formSnapshot() => jsonEncode([
    _nameController.text,
    _imageUrlController.text,
    _listingUrlController.text,
    _selectedCategoryId,
    _runOffsiteAds,
    _passThroughController.text,
    _currentSizeNames,
    [for (final controller in _sizeDayControllers) controller.text],
    [for (final controller in _sizeHourControllers) controller.text],
    [for (final controller in _sizeGramControllers) controller.text],
  ]);

  bool get _hasUnsavedChanges => _formSnapshot() != _savedFormSnapshot;

  void _onFormChanged() {
    setState(() {});
  }

  /// Builds a map from size name to existing ProductVariation, for pre-filling controllers.
  /// Prefers the new-style dynamic variations; falls back to legacy S/M/L fields.
  Map<String, ProductVariation> _buildExistingVariationMap() {
    if (_savedProduct == null) return {};
    final product = _savedProduct!;
    if (product.additionalVariations != null &&
        product.additionalVariationNames != null &&
        product.additionalVariations!.isNotEmpty) {
      final map = <String, ProductVariation>{};
      final names = product.additionalVariationNames!;
      final vars = product.additionalVariations!;
      for (int i = 0; i < names.length && i < vars.length; i++) {
        map[names[i]] = vars[i];
      }
      return map;
    }
    // Legacy fallback
    return {
      'Small': product.smallVariation,
      'Medium': product.mediumVariation,
      'Large': product.largeVariation,
    };
  }

  /// (Re)initializes variation controllers for the given category.
  /// Typed values are kept when a variation name still exists.
  /// Dispose of the previous controllers is deferred when this runs during
  /// setState, so the outgoing fields are not disposed while still mounted.
  void _initializeSizeControllers(String categoryId, {bool deferDispose = false}) {
    final state = context.read<DataBloc>().state;
    if (state.categories.isEmpty) return;
    final category = state.categories.firstWhere(
      (c) => c.id == categoryId,
      orElse: () => state.categories.first,
    );
    final typed = <String, List<String>>{};
    for (var i = 0; i < _currentSizeNames.length; i++) {
      if (i >= _sizeDayControllers.length) break;
      typed[_currentSizeNames[i]] = [
        _sizeDayControllers[i].text,
        _sizeHourControllers[i].text,
        _sizeGramControllers[i].text,
      ];
    }
    final oldDays = List<TextEditingController>.of(_sizeDayControllers);
    final oldHours = List<TextEditingController>.of(_sizeHourControllers);
    final oldGrams = List<TextEditingController>.of(_sizeGramControllers);
    final oldTabs = _tabController;
    _sizeDayControllers.clear();
    _sizeHourControllers.clear();
    _sizeGramControllers.clear();

    _currentSizeNames = category.effectiveSizeNames;
    _tabController = TabController(
      length: _currentSizeNames.isEmpty ? 1 : _currentSizeNames.length,
      vsync: this,
    );

    final existingMap = _buildExistingVariationMap();
    for (final sizeName in _currentSizeNames) {
      final kept = typed[sizeName];
      if (kept != null) {
        _sizeDayControllers.add(TextEditingController(text: kept[0]));
        _sizeHourControllers.add(TextEditingController(text: kept[1]));
        _sizeGramControllers.add(TextEditingController(text: kept[2]));
        continue;
      }
      final existing = existingMap[sizeName];
      final hasTime = existing != null && existing.printTimeHours > 0;
      _sizeDayControllers.add(TextEditingController(
        text: hasTime ? existing.printDays.toString() : '',
      ));
      _sizeHourControllers.add(TextEditingController(
        text: hasTime ? _trimNumber(existing.printRemainderHours) : '',
      ));
      _sizeGramControllers.add(TextEditingController(
        text: (existing != null && existing.filamentGrams > 0)
            ? _trimNumber(existing.filamentGrams)
            : '',
      ));
    }
    for (final controller in [
      ..._sizeDayControllers,
      ..._sizeHourControllers,
      ..._sizeGramControllers,
    ]) {
      controller.addListener(_onFormChanged);
    }

    void disposeOld() {
      for (final controller in [...oldDays, ...oldHours, ...oldGrams]) {
        controller.dispose();
      }
      oldTabs?.dispose();
    }
    if (deferDispose) {
      WidgetsBinding.instance.addPostFrameCallback((_) => disposeOld());
    } else {
      disposeOld();
    }
  }

  @override
  void initState() {
    super.initState();
    _savedProduct = widget.product;
    
    _nameController = TextEditingController(text: widget.product?.name ?? '');
    _imageUrlController = TextEditingController(text: widget.product?.imageUrl ?? '');
    _listingUrlController = TextEditingController(text: widget.product?.listingUrl ?? '');
    _runOffsiteAds = widget.product?.runOffsiteAds ?? false;
    _passThroughController = TextEditingController(
      text: _trimNumber(widget.product?.shippingPassThroughPct ?? 100),
    );

    // Set initial category and initialize size controllers
    final categories = context.read<DataBloc>().state.categories;
    _selectedCategoryId = widget.product?.categoryId ?? (categories.isNotEmpty ? categories.first.id : 'default_3d_models');
    _initializeSizeControllers(_selectedCategoryId);
    _variationFieldsReady = categories.isNotEmpty;
    _savedFormSnapshot = _formSnapshot();
    for (final controller in [
      _nameController,
      _imageUrlController,
      _listingUrlController,
      _passThroughController,
    ]) {
      controller.addListener(_onFormChanged);
    }

    // If editing, show existing prices immediately
    if (_isEditing) {
      _showExistingPrices();
    }
  }
  
  @override
  void dispose() {
    _tabController?.dispose();
    _nameController.dispose();
    _imageUrlController.dispose();
    _listingUrlController.dispose();
    _passThroughController.dispose();
    for (final c in _sizeDayControllers) {
      c.dispose();
    }
    for (final c in _sizeHourControllers) {
      c.dispose();
    }
    for (final c in _sizeGramControllers) {
      c.dispose();
    }
    super.dispose();
  }
  
  void _showExistingPrices() {
    _refreshBreakdown();
  }

  void _refreshBreakdown() {
    final priced = _priceFromForm();
    _breakdowns = priced == null ? {} : _breakdownsFor(priced);
  }

  double _hoursAt(int index) {
    final days = double.tryParse(_sizeDayControllers[index].text) ?? 0;
    final hours = double.tryParse(_sizeHourControllers[index].text) ?? 0;
    final total = (days < 0 ? 0 : days) * 24 + (hours < 0 ? 0 : hours);
    return total < 0 ? 0.0 : total.toDouble();
  }

  Map<String, VariationBreakdown> _breakdownsFor(Product product) {
    final state = context.read<DataBloc>().state;
    if (state.categories.isEmpty) return {};
    final category = state.categories.firstWhere(
      (item) => item.id == product.categoryId,
      orElse: () => state.categories.first, 
    );
    final result = <String, VariationBreakdown>{};
    final names = product.additionalVariationNames ?? [];
    final variations = product.additionalVariations ?? [];
    for (var i = 0; i < variations.length && i < names.length; i++) {
      final variation = variations[i];
      if (variation.printTimeHours <= 0 || variation.filamentGrams <= 0) continue;
      result[names[i]] = breakdownForVariation(
        variation: variation,
        category: category,
        settings: state.settings,
        printers: state.printers,
        stores: state.storePresets,
        runOffsiteAds: product.runOffsiteAds,
        shippingPassThroughPct: product.shippingPassThroughPct,
      );
    }
    return result;
  }

  Product? _priceFromForm() {
    final state = context.read<DataBloc>().state;
    if (state.categories.isEmpty) return null;
    final category = state.categories.firstWhere(
      (item) => item.id == _selectedCategoryId,
      orElse: () => state.categories.first,
    );
    final savedNames = <String>[];
    final savedVars = <ProductVariation>[];
    final slotCount = _currentSizeNames.length < _sizeDayControllers.length
        ? _currentSizeNames.length
        : _sizeDayControllers.length;
    for (var i = 0; i < slotCount; i++) {
      final hours = _hoursAt(i);
      final grams = double.tryParse(_sizeGramControllers[i].text) ?? 0;
      // Keep blank slots so the first-variation cap and gaps stay on the
      // category's ordered variations instead of shifting onto the next filled one.
      savedNames.add(_currentSizeNames[i]);
      savedVars.add(ProductVariation(printTimeHours: hours < 0 ? 0 : hours, filamentGrams: grams < 0 ? 0 : grams));
    }
    final legacySmall = savedVars.isNotEmpty ? savedVars[0] : ProductVariation();
    final legacyMedium = savedVars.length > 1 ? savedVars[1] : ProductVariation();
    final legacyLarge = savedVars.length > 2 ? savedVars[2] : ProductVariation();
    final draft = Product(
      id: _savedProduct?.id ?? const Uuid().v4(),
      name: _nameController.text,
      imageUrl: _imageUrlController.text,
      listingUrl: _listingUrlController.text,
      smallVariation: legacySmall,
      mediumVariation: legacyMedium,
      largeVariation: legacyLarge,
      categoryId: _selectedCategoryId,
      totalSales: _savedProduct?.totalSales ?? 0,
      totalRevenue: _savedProduct?.totalRevenue ?? 0,
      smallMulticolorVariation: _savedProduct?.smallMulticolorVariation,
      mediumMulticolorVariation: _savedProduct?.mediumMulticolorVariation,
      largeMulticolorVariation: _savedProduct?.largeMulticolorVariation,
      additionalVariations: savedVars.isNotEmpty ? savedVars : null,
      additionalVariationNames: savedNames.isNotEmpty ? savedNames : null,
      runOffsiteAds: _runOffsiteAds,
      shippingPassThroughPct: double.tryParse(_passThroughController.text) ?? 100,
    );
    return computeProductPricing(draft, category, state.settings, state.printers, state.storePresets);
  }

  void _copyQuote({String? variation}) {
    setState(_refreshBreakdown);
    final state = context.read<DataBloc>().state;
    if (state.categories.isEmpty) return;
    final category = state.categories.firstWhere(
      (item) => item.id == _selectedCategoryId,
      orElse: () => state.categories.first,
    );
    final name = _nameController.text.trim().isEmpty ? 'Product' : _nameController.text.trim();
    final parts = [
      for (final entry in _breakdowns.entries)
        if (variation == null || entry.key == variation)
          buildVariationQuoteText(
            title: '$name — ${entry.key}',
            breakdown: entry.value,
            category: category,
            settings: state.settings,
            printers: state.printers,
            stores: state.storePresets,
            runOffsiteAds: _runOffsiteAds,
          ),
    ];
    if (parts.isEmpty) return;
    Clipboard.setData(ClipboardData(text: parts.join('\n\n')));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(variation == null ? 'Product quote copied' : '$variation quote copied'),
        backgroundColor: Colors.green,
      ),
    );
  }

  bool _calculateAndSave() {
    if (!_formKey.currentState!.validate()) return false;
    final product = _priceFromForm();
    if (product == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('A category is required to save a product.')),
      );
      return false;
    }
    final wasEditing = _isEditing;
    if (wasEditing) {
      context.read<DataBloc>().add(UpdateProduct(product));
    } else {
      context.read<DataBloc>().add(AddProduct(product));
    }
    setState(() {
      _breakdowns = _breakdownsFor(product);
      _savedProduct = product;
      _savedFormSnapshot = _formSnapshot();
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Product ${wasEditing ? "Updated" : "Saved"}!'), backgroundColor: Colors.green),
    );
    return true;
  }

  Future<void> _confirmExit() async {
    if (_confirmingExit) return;
    _confirmingExit = true;
    final choice = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Unsaved changes'),
        content: const Text('Save your changes before leaving?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, 'discard'),
            child: const Text('Discard'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, 'save'),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    _confirmingExit = false;
    if (!mounted) return;
    if (choice == 'discard' || (choice == 'save' && _calculateAndSave())) {
      Navigator.of(context).pop();
    }
  }

  void _deleteProduct() {
      showDialog(
        context: context,
        builder: (BuildContext ctx) {
          return AlertDialog(
            title: const Text('Confirm Delete'),
            content: const Text('Are you sure you want to delete this product?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () {
                  context.read<DataBloc>().add(DeleteProduct(_savedProduct!.id));
                  Navigator.of(ctx).pop(); 
                  Navigator.of(context).pop(); 
                },
                child: const Text('Delete', style: TextStyle(color: Colors.redAccent)),
              ),
            ],
          );
        },
      );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_hasUnsavedChanges,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _confirmExit();
      },
      child: Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? 'Edit Product' : 'Add Product'),
        actions: [
            if (_isEditing)
                IconButton(
                    icon: const Icon(Icons.delete),
                    onPressed: _deleteProduct,
                )
        ],
      ),
      body: BlocBuilder<DataBloc, DataState>(
        builder: (context, state) {
          if (!_variationFieldsReady && state.categories.isNotEmpty) {
            _variationFieldsReady = true;
            final categoryId = widget.product?.categoryId ?? state.categories.first.id;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              setState(() {
                final wasUnchanged = !_hasUnsavedChanges;
                _selectedCategoryId = categoryId;
                _initializeSizeControllers(categoryId, deferDispose: true);
                if (wasUnchanged) _savedFormSnapshot = _formSnapshot();
                _refreshBreakdown();
              });
            });
          }
          return SingleChildScrollView(
            padding: const EdgeInsets.all(16.0),
            child: MosaicGrid(
              children: [
                if (_breakdowns.isNotEmpty) _buildResultsCard(),
                Column(
                  children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.info_outline, color: Theme.of(context).colorScheme.primary),
                              const SizedBox(width: 12),
                              Text(
                                'Product Information',
                                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          _buildTextField(_nameController, 'Product Name'),
                          const SizedBox(height: 12),
                          DropdownButtonFormField<String>(
                            initialValue: _selectedCategoryId,
                            decoration: const InputDecoration(
                              labelText: 'Category',
                              border: OutlineInputBorder(),
                            ),
                            items: state.categories.map((category) {
                              return DropdownMenuItem<String>(
                                value: category.id,
                                child: Text(category.name),
                              );
                            }).toList(),
                            onChanged: (value) {
                              if (value != null && value != _selectedCategoryId) {
                                setState(() {
                                  _selectedCategoryId = value;
                                  _initializeSizeControllers(value, deferDispose: true);
                                  _refreshBreakdown();
                                });
                              }
                            },
                          ),
                          const SizedBox(height: 12),
                          _buildTextField(
                            _imageUrlController,
                            'Image URL (Optional)',
                            isRequired: false,
                            onChanged: (_) => setState(() {}),
                          ),
                          if (_imageUrlController.text.trim().isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                ProductImage(
                                  url: _imageUrlController.text,
                                  width: 120,
                                  height: 120,
                                  borderRadius: 12,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    'Preview. Shows a placeholder if the image cannot be loaded.',
                                    style: TextStyle(fontSize: 12, color: Colors.grey[500]),
                                  ),
                                ),
                              ],
                            ),
                          ],

                          const SizedBox(height: 12),
                          _buildTextField(_listingUrlController, 'Etsy Listing URL (Optional)', isRequired: false),
                          const SizedBox(height: 4),
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Run offsite ads'),
                            subtitle: const Text('Adds this store\'s offsite ads fee to the item price'),
                            value: _runOffsiteAds,
                            onChanged: (value) => setState(() {
                              _runOffsiteAds = value;
                              _refreshBreakdown();
                            }),
                          ),
                          _buildTextField(
                            _passThroughController,
                            'Shipping passed to customer (%)',
                            isRequired: false,
                            onChanged: (_) => setState(_refreshBreakdown),
                          ),
                          Text(
                            'When a store\'s free-shipping rule triggers, this percent of the category shipping estimate is baked into the item. 100% is the default.',
                            style: TextStyle(fontSize: 12, color: Colors.grey[500]),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            const SizedBox(height: 16),
            Card(
              child: ExpansionTile(
                initiallyExpanded: false,
                leading: Icon(Icons.straighten, color: Theme.of(context).colorScheme.primary),
                title: Text(
                  'Variations',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                children: [
                  if (_currentSizeNames.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(16.0),
                      child: Text('No variations configured for this category. Edit the category to add variations.'),
                    ),
                  if (_currentSizeNames.isNotEmpty) ...[
                    TabBar(
                      controller: _tabController!,
                      labelColor: Theme.of(context).colorScheme.primary,
                      isScrollable: true,
                      tabs: _currentSizeNames.map((name) => Tab(text: name)).toList(),
                    ),
                    SizedBox(
                      height: 250,
                      child: TabBarView(
                        controller: _tabController!,
                        children: List.generate(
                          _currentSizeNames.length,
                          (i) => _buildVariationTab(_sizeDayControllers[i], _sizeHourControllers[i], _sizeGramControllers[i]),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              height: 54,
              width: double.infinity,
              child: ElevatedButton.icon(
                icon: const Icon(Icons.calculate),
                label: Text(
                  _isEditing ? 'Recalculate & Save' : 'Calculate & Save',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                onPressed: _calculateAndSave,
              ),
            ),
                  ],
                ),
          ],
        ),
      );
        },
      ),
      ),
    );
  }

  Widget _buildVariationTab(
    TextEditingController dayController,
    TextEditingController hourController,
    TextEditingController gramController,
  ) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16.0),
        child: Column(
          children: [
            _buildTextField(dayController, 'Print Time (days)', isRequired: false, onChanged: (_) => setState(_refreshBreakdown)),
            const SizedBox(height: 12),
            _buildTextField(hourController, 'Print Time (hours)', isRequired: false, onChanged: (_) => setState(_refreshBreakdown)),
            const SizedBox(height: 12),
            _buildTextField(gramController, 'Filament Used (grams)', isRequired: false, onChanged: (_) => setState(_refreshBreakdown)),
          ],
        ),
      );
  }

  Widget _buildTextField(TextEditingController controller, String label, {bool isRequired = true, ValueChanged<String>? onChanged}) {
    TextInputType keyboardType = (label.contains('URL') || label.contains('Name'))
        ? TextInputType.text
        : const TextInputType.numberWithOptions(decimal: true);

    return TextFormField(
        controller: controller,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
        keyboardType: keyboardType,
        onChanged: onChanged,
        validator: (value) {
          if (isRequired && (value == null || value.isEmpty)) {
            return 'This field is required';
          }
          if (keyboardType != TextInputType.text && value != null && value.isNotEmpty && double.tryParse(value) == null) {
            return 'Please enter a valid number';
          }
          return null;
        },
      );
  }
  
  Widget _moneyLine(String label, double amount, {bool emphasis = false, Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Row(
        children: [
          Expanded(child: Text(label, style: TextStyle(fontSize: 12, color: color ?? Colors.grey[400], fontWeight: emphasis ? FontWeight.w600 : FontWeight.normal))),
          Text(
            '\$${amount.toStringAsFixed(2)}',
            style: TextStyle(fontSize: 12, fontWeight: emphasis ? FontWeight.bold : FontWeight.normal, color: color),
          ),
        ],
      ),
    );
  }

  Widget _buildResultsCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.receipt_long, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text('Price overview', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                ),
                if (_breakdowns.length > 1)
                  TextButton.icon(
                    icon: const Icon(Icons.copy, size: 18),
                    label: const Text('Copy product'),
                    onPressed: () => _copyQuote(),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            const Text('Final prices per item · Select a variation for the full breakdown',
                style: TextStyle(fontSize: 12, color: kMutedText)),
            const SizedBox(height: 12),
            ..._breakdowns.entries.map((entry) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Material(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => _showBreakdown(entry.key, entry.value),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(entry.key, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                                const SizedBox(height: 4),
                                Wrap(
                                  spacing: 20,
                                  runSpacing: 4,
                                  children: [
                                    for (final store in entry.value.stores)
                                      Text(
                                        '${store.storeName}: ${_quoteMoney(store.finalPrice)}',
                                        style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.bold),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const Icon(Icons.chevron_right),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  void _showBreakdown(String name, VariationBreakdown breakdown) {
    final quote = breakdown.product;
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('$name · Pricing breakdown'),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('${formatPrintTime(quote.hours)} · Per item', style: const TextStyle(color: kMutedText)),
                const SizedBox(height: 12),
                _moneyLine('Power', quote.powerCost),
                _moneyLine('Machine wear', quote.wearCost),
                _moneyLine('Machine cost', quote.machineCost, emphasis: true),
                _moneyLine('Filament', quote.filamentCost),
                _moneyLine('Labor', quote.laborCost),
                _moneyLine('License share', quote.licenseShare),
                _moneyLine('Reprint buffer', quote.reprintBuffer),
                _moneyLine('Product cost', quote.productCost, emphasis: true),
                for (final store in breakdown.stores) ...[
                  const Divider(height: 28),
                  Text('${store.storeName} · ${_quoteMoney(store.finalPrice)}',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Theme.of(context).colorScheme.primary)),
                  if ((store.finalPrice - store.preAdjustmentPrice).abs() >= 0.5)
                    Text('Before adjustment: ${_quoteMoney(store.preAdjustmentPrice)}'),
                  const SizedBox(height: 12),
                  _CostPieChart(productCost: quote.productCost, store: store),
                  const SizedBox(height: 12),
                  _moneyLine('Listing fee', store.listingFee),
                  _moneyLine('Payment fixed', store.paymentFixed),
                                  _moneyLine(store.storeId == StorePreset.etsyId ? 'Etsy Plus / order' : 'Plan / order', store.etsyPlusPerOrder),
                  _moneyLine('Variable fees', store.variableFees),
                  _moneyLine('Return allowance', store.returnAllowance),
                  _moneyLine(store.shippingAbsorbed ? 'Shipping baked in' : 'Shipping not included', store.absorbedShipping),
                  _moneyLine('Store cost', store.storeCost, emphasis: true),
                  _moneyLine('Final cost', store.finalCost, emphasis: true),
                  _moneyLine('Net profit', store.netProfit, emphasis: true, color: store.netProfit < 0 ? Colors.redAccent : Colors.greenAccent),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton.icon(
            onPressed: () => _copyQuote(variation: name),
            icon: const Icon(Icons.copy, size: 18),
            label: const Text('Copy quote'),
          ),
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
        ],
      ),
    );
  }
}

class _CostPieChart extends StatelessWidget {
  final double productCost;
  final StorePriceQuote store;

  const _CostPieChart({required this.productCost, required this.store});

  @override
  Widget build(BuildContext context) {
    final parts = <(String, double, Color)>[
      ('Product cost', productCost, Colors.tealAccent),
      ('Store fees', store.listingFee + store.paymentFixed + store.etsyPlusPerOrder + store.variableFees, Colors.lightBlueAccent),
      ('Returns', store.returnAllowance, Colors.amberAccent),
      ('Shipping', store.absorbedShipping, Colors.deepPurpleAccent),
      ('Net profit', store.netProfit, Colors.greenAccent),
    ];
    final values = parts.map((part) => part.$2.isFinite && part.$2 > 0 ? part.$2 : 0.0).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 20,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 120,
              height: 120,
              child: CustomPaint(
                painter: _CostPiePainter(values, parts.map((part) => part.$3).toList()),
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final part in parts)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(width: 10, height: 10, color: part.$3),
                        const SizedBox(width: 8),
                        Text('${part.$1}: ${_quoteMoney(part.$2)}'),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ),
        if (parts.any((part) => part.$2 < 0))
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text('Chart shows positive amounts only; negative amounts are shown in the legend.',
                style: TextStyle(fontSize: 12, color: kMutedText)),
          ),
      ],
    );
  }
}

class _CostPiePainter extends CustomPainter {
  final List<double> values;
  final List<Color> colors;

  const _CostPiePainter(this.values, this.colors);

  @override
  void paint(Canvas canvas, Size size) {
    final total = values.fold<double>(0, (sum, value) => sum + value);
    final rect = Offset.zero & size;
    if (total <= 0 || !total.isFinite) {
      canvas.drawOval(rect, Paint()..color = kSurfaceColor);
      return;
    }
    var start = -math.pi / 2;
    for (var i = 0; i < values.length; i++) {
      final sweep = values[i] / total * 2 * math.pi;
      canvas.drawArc(rect, start, sweep, true, Paint()..color = colors[i]);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _CostPiePainter oldDelegate) => true;
}

// --- Spreadsheet View Page ---
class SpreadsheetPage extends StatefulWidget {
  const SpreadsheetPage({super.key});

  @override
  _SpreadsheetPageState createState() => _SpreadsheetPageState();
}

class _SpreadsheetPageState extends State<SpreadsheetPage> {
  bool _settingsModified = false;
  late TextEditingController _electricityController;
  late TextEditingController _hourlyWageController;
  final Map<String, TextEditingController> _categoryControllers = {};

  @override
  void initState() {
    super.initState();
    final s = context.read<DataBloc>().state.settings;
    _electricityController = TextEditingController(text: s.electricityCostKwh.toString())
      ..addListener(_onChanged);
    _hourlyWageController = TextEditingController(text: s.hourlyWage.toString())
      ..addListener(_onChanged);
  }

  @override
  void dispose() {
    _electricityController.dispose();
    _hourlyWageController.dispose();
    for (final c in _categoryControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _onChanged() {
    if (!_settingsModified) setState(() => _settingsModified = true);
  }

  /// Lazily creates and caches a controller for a category field.
  TextEditingController _catCtrl(String catId, String field, double defaultVal) {
    final key = '${catId}_$field';
    if (!_categoryControllers.containsKey(key)) {
      _categoryControllers[key] = TextEditingController(text: defaultVal.toString())
        ..addListener(_onChanged);
    }
    return _categoryControllers[key]!;
  }

  void _applyAndRecalculate() {
    final state = context.read<DataBloc>().state;

    final newSettings = Settings.defaults()
      ..electricityCostKwh = double.tryParse(_electricityController.text) ?? state.settings.electricityCostKwh
      ..hourlyWage = double.tryParse(_hourlyWageController.text) ?? state.settings.hourlyWage;

    double getVal(Category cat, String field, double def) =>
        double.tryParse(_catCtrl(cat.id, field, def).text) ?? def;

    final updatedCategories = state.categories.map((cat) => Category(
      id: cat.id,
      name: cat.name,
      filamentCostPerKg: getVal(cat, 'filamentCostPerKg', cat.filamentCostPerKg),
      shippingCost: getVal(cat, 'shippingCost', cat.shippingCost),
      profitMargin: getVal(cat, 'profitMargin', cat.profitMargin).clamp(0, 80).toDouble(),
      licensePerYear: getVal(cat, 'licensePerYear', cat.licensePerYear),
      licenseUnitsPerYear: getVal(cat, 'licenseUnitsPerYear', cat.licenseUnitsPerYear),
      laborMinutes: getVal(cat, 'laborMinutes', cat.laborMinutes),
      reprintBufferPct: getVal(cat, 'reprintBufferPct', cat.reprintBufferPct),
      smallPriceCap: getVal(cat, 'smallPriceCap', cat.smallPriceCap),
      multicolorSmallPriceCap: cat.multicolorSmallPriceCap,
      multicolorSmallPriceMin: cat.multicolorSmallPriceMin,
      variationSizeNames: cat.variationSizeNames,
    )).toList();

    context.read<DataBloc>().add(RecalculateAllPrices(
      settings: newSettings,
      categories: updatedCategories,
    ));

    setState(() => _settingsModified = false);

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Settings saved & all prices recalculated!'),
        backgroundColor: Colors.green,
        duration: Duration(seconds: 3),
      ),
    );
  }

  // ── compact text field for global settings ──────────────────────────────
  Widget _globalField(TextEditingController ctrl, String label, {double width = 140}) {
    return SizedBox(
      width: width,
      child: TextField(
        controller: ctrl,
        style: const TextStyle(fontSize: 13),
        decoration: InputDecoration(
          labelText: label,
          labelStyle: const TextStyle(fontSize: 11),
          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          border: const OutlineInputBorder(),
          isDense: true,
        ),
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
      ),
    );
  }

  // ── compact text field for category table cells ──────────────────────────
  Widget _catField(TextEditingController ctrl, {double width = 82}) {
    return SizedBox(
      width: width,
      child: TextField(
        controller: ctrl,
        style: const TextStyle(fontSize: 12),
        textAlign: TextAlign.center,
        decoration: const InputDecoration(
          contentPadding: EdgeInsets.symmetric(horizontal: 4, vertical: 8),
          border: OutlineInputBorder(),
          isDense: true,
        ),
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
      ),
    );
  }

  Widget _colHeader(String text, double width) => SizedBox(
        width: width,
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.bold,
            color: Colors.grey[400],
          ),
          overflow: TextOverflow.ellipsis,
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Spreadsheet View'),
        actions: [
          if (_settingsModified)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: TextButton.icon(
                icon: const Icon(Icons.check_circle, color: Colors.amber),
                label: const Text('Apply', style: TextStyle(color: Colors.amber, fontWeight: FontWeight.bold)),
                onPressed: _applyAndRecalculate,
              ),
            ),
        ],
      ),
      body: BlocBuilder<DataBloc, DataState>(
        builder: (context, state) {
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _buildGlobalSettingsCard(state),
              const SizedBox(height: 16),
              _buildCategorySettingsCard(state),
              const SizedBox(height: 12),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: _settingsModified
                    ? SizedBox(
                        key: const ValueKey('applyBtn'),
                        width: double.infinity,
                        height: 52,
                        child: ElevatedButton.icon(
                          icon: const Icon(Icons.play_circle_filled),
                          label: const Text(
                            'Apply Changes & Recalculate All Prices',
                            style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                          ),
                          onPressed: _applyAndRecalculate,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.amber[700],
                            foregroundColor: Colors.black,
                          ),
                        ),
                      )
                    : const SizedBox.shrink(key: ValueKey('noBtn')),
              ),
              const SizedBox(height: 16),
              _buildProductTable(state),
              const SizedBox(height: 24),
            ],
          );
        },
      ),
    );
  }

  Widget _buildGlobalSettingsCard(DataState state) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.public, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 8),
                const Text(
                  'Global Settings',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                const SizedBox(width: 8),
                Text(
                  '— applied to all categories',
                  style: TextStyle(fontSize: 12, color: Colors.grey[500], fontStyle: FontStyle.italic),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                _globalField(_electricityController, 'Electricity \$/kWh'),
                _globalField(_hourlyWageController, 'Hourly Wage \$/hr'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCategorySettingsCard(DataState state) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.category, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 8),
                const Text(
                  'Per-Category Settings',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                const Spacer(),
                Text(
                  'scroll →',
                  style: TextStyle(fontSize: 11, color: Colors.grey[600], fontStyle: FontStyle.italic),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header row
                  Row(
                    children: [
                      _colHeader('Category', 148),
                      _colHeader('Fil/kg \$', 82),
                      const SizedBox(width: 4),
                      _colHeader('Labor min', 82),
                      const SizedBox(width: 4),
                      _colHeader('License \$/yr', 88),
                      const SizedBox(width: 4),
                      _colHeader('Models/yr', 82),
                      const SizedBox(width: 4),
                      _colHeader('Reprint %', 82),
                      const SizedBox(width: 4),
                      _colHeader('Shipping \$', 82),
                      const SizedBox(width: 4),
                      _colHeader('Profit %', 82),
                      const SizedBox(width: 4),
                      _colHeader('1st Cap \$', 82),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Divider(height: 1),
                  const SizedBox(height: 8),
                  ...state.categories.map((cat) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        // Category name + edit link
                        SizedBox(
                          width: 148,
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  cat.name,
                                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              InkWell(
                                onTap: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(builder: (_) => CategoryEditPage(category: cat)),
                                ),
                                borderRadius: BorderRadius.circular(4),
                                child: Padding(
                                  padding: const EdgeInsets.all(2),
                                  child: Icon(Icons.open_in_new, size: 14, color: Colors.grey[500]),
                                ),
                              ),
                              const SizedBox(width: 4),
                            ],
                          ),
                        ),
                        _catField(_catCtrl(cat.id, 'filamentCostPerKg', cat.filamentCostPerKg)),
                        const SizedBox(width: 4),
                        _catField(_catCtrl(cat.id, 'laborMinutes', cat.laborMinutes)),
                        const SizedBox(width: 4),
                        _catField(_catCtrl(cat.id, 'licensePerYear', cat.licensePerYear), width: 88),
                        const SizedBox(width: 4),
                        _catField(_catCtrl(cat.id, 'licenseUnitsPerYear', cat.licenseUnitsPerYear)),
                        const SizedBox(width: 4),
                        _catField(_catCtrl(cat.id, 'reprintBufferPct', cat.reprintBufferPct)),
                        const SizedBox(width: 4),
                        _catField(_catCtrl(cat.id, 'shippingCost', cat.shippingCost)),
                        const SizedBox(width: 4),
                        _catField(_catCtrl(cat.id, 'profitMargin', cat.profitMargin)),
                        const SizedBox(width: 4),
                        _catField(_catCtrl(cat.id, 'smallPriceCap', cat.smallPriceCap)),
                      ],
                    ),
                  )),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProductTable(DataState state) {
    if (state.products.isEmpty) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Center(
            child: Column(
              children: [
                Icon(Icons.table_chart_outlined, size: 52, color: Colors.grey[600]),
                const SizedBox(height: 12),
                Text('No products yet', style: TextStyle(color: Colors.grey[500], fontSize: 16)),
                const SizedBox(height: 4),
                Text('Add products from the Products tab', style: TextStyle(color: Colors.grey[600], fontSize: 13)),
              ],
            ),
          ),
        ),
      );
    }

    final catNames = {for (final c in state.categories) c.id: c.name};

    // Collect all unique size names in order: from categories first, then products (for legacy)
    final orderedSizeNames = <String>[];
    for (final cat in state.categories) {
      for (final name in cat.effectiveSizeNames) {
        if (!orderedSizeNames.contains(name)) orderedSizeNames.add(name);
      }
    }
    var hasLegacyOnlyProduct = false;
    for (final product in state.products) {
      final names = product.additionalVariationNames;
      if (names != null && names.isNotEmpty) {
        for (final name in names) {
          if (!orderedSizeNames.contains(name)) orderedSizeNames.add(name);
        }
      } else {
        // Product uses legacy small/medium/large variations
        hasLegacyOnlyProduct = true;
      }
    }
    // If any product relies on legacy small/medium/large keys, ensure those columns exist
    if (hasLegacyOnlyProduct) {
      for (final legacyName in const ['Small', 'Medium', 'Large']) {
        if (!orderedSizeNames.contains(legacyName)) {
          orderedSizeNames.add(legacyName);
        }
      }
    }

    // Helper: get size-name → variation map for a product
    Map<String, ProductVariation> getProductVariationsBySize(Product product) {
      if (product.additionalVariations != null &&
          product.additionalVariationNames != null &&
          product.additionalVariations!.isNotEmpty) {
        final map = <String, ProductVariation>{};
        final names = product.additionalVariationNames!;
        final vars = product.additionalVariations!;
        for (int i = 0; i < names.length && i < vars.length; i++) {
          map[names[i]] = vars[i];
        }
        return map;
      }
      return {
        'Small': product.smallVariation,
        'Medium': product.mediumVariation,
        'Large': product.largeVariation,
      };
    }

    String priceStr(double p) => p > 0 ? '\$${p.toStringAsFixed(0)}' : '–';
    String profitStr(double p) => p > 0 ? '\$${p.toStringAsFixed(2)}' : '–';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.table_chart, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 8),
                const Text(
                  'Product Pricing Overview',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                const Spacer(),
                Text(
                  '${state.products.length} product${state.products.length == 1 ? '' : 's'}  •  scroll →',
                  style: TextStyle(fontSize: 12, color: Colors.grey[500]),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                headingRowHeight: 38,
                dataRowMinHeight: 38,
                dataRowMaxHeight: 52,
                columnSpacing: 10,
                horizontalMargin: 6,
                headingTextStyle: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 11,
                  color: Colors.grey[300],
                ),
                dataTextStyle: const TextStyle(fontSize: 12),
                columns: [
                  const DataColumn(label: Text('Product')),
                  const DataColumn(label: Text('Category')),
                  for (final sizeName in orderedSizeNames) ...[
                    DataColumn(label: Text('$sizeName Price'), numeric: true),
                    DataColumn(label: Text('$sizeName Profit'), numeric: true),
                  ],
                  const DataColumn(label: Text('Sales'), numeric: true),
                  const DataColumn(label: Text('Revenue'), numeric: true),
                ],
                rows: state.products.map((product) {
                  final catName = catNames[product.categoryId] ?? '–';
                  final primary = Theme.of(context).colorScheme.secondary;
                  final varMap = getProductVariationsBySize(product);

                  DataCell priceCell(double price) => DataCell(Text(
                    priceStr(price),
                    style: TextStyle(
                      color: price > 0 ? primary : Colors.grey,
                      fontWeight: price > 0 ? FontWeight.bold : FontWeight.normal,
                    ),
                  ));
                  DataCell profitCell(double profit) => DataCell(Text(
                    profitStr(profit),
                    style: TextStyle(
                      color: profit > 0 ? Colors.greenAccent : Colors.grey,
                    ),
                  ));

                  return DataRow(
                    onSelectChanged: (_) {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => ProductDetailPage(product: product)),
                      );
                    },
                    cells: [
                      DataCell(SizedBox(
                        width: 150,
                        child: Text(
                          product.name,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      )),
                      DataCell(SizedBox(
                        width: 100,
                        child: Text(catName, overflow: TextOverflow.ellipsis),
                      )),
                      for (final sizeName in orderedSizeNames) ...[
                        priceCell(varMap[sizeName]?.etsyPrice ?? 0),
                        profitCell(varMap[sizeName]?.profit ?? 0),
                      ],
                      DataCell(Text('${product.totalSales}')),
                      DataCell(Text(
                        '\$${product.totalRevenue.toStringAsFixed(2)}',
                        style: const TextStyle(color: Colors.amber),
                      )),
                    ],
                  );
                }).toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
