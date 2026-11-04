/// What a product is in the store.
enum InAppPurchaseProductType {
  /// Unknown: treated as a subscription.
  unknown,
  subscription,

  /// Bought again and again (e.g. coins).
  consumable,

  /// Bought once and kept (e.g. lifetime).
  nonConsumable;

  bool get isSubscription => this == subscription || this == unknown;

  bool get isConsumable => this == consumable;

  bool get isNonConsumable => this == nonConsumable;
}

class InAppPurchaseProduct {
  final String? id;
  final String? plan;
  final InAppPurchaseProductType type;

  /// The store's title.
  final String? title;
  final String? description;
  final double? price;
  final double? usdPrice;
  final String? priceString;
  final String? currencyCode;
  final String? currencySymbol;

  /// A subscription's billing period, ISO 8601 (e.g. `P1W`, `P1M`, `P1Y`).
  final String? period;

  /// The introductory offer (a free trial when its price is 0).
  final double? introPrice;
  final String? introPriceString;

  /// The introductory offer's period, ISO 8601 (e.g. `P3D`).
  final String? introPeriod;

  final Object? raw;

  bool get hasFreeTrial => introPeriod != null && introPrice == 0;

  const InAppPurchaseProduct({
    this.id,
    this.plan,
    this.type = InAppPurchaseProductType.unknown,
    this.title,
    this.description,
    this.price,
    this.usdPrice,
    this.priceString,
    this.currencyCode,
    this.currencySymbol,
    this.period,
    this.introPrice,
    this.introPriceString,
    this.introPeriod,
    this.raw,
  });

  InAppPurchaseProduct copyWith({
    String? id,
    String? plan,
    InAppPurchaseProductType? type,
    String? title,
    String? description,
    double? price,
    double? usdPrice,
    String? priceString,
    String? currencyCode,
    String? currencySymbol,
    String? period,
    double? introPrice,
    String? introPriceString,
    String? introPeriod,
    Object? raw,
  }) {
    return InAppPurchaseProduct(
      id: id ?? this.id,
      plan: plan ?? this.plan,
      type: type ?? this.type,
      title: title ?? this.title,
      description: description ?? this.description,
      price: price ?? this.price,
      usdPrice: usdPrice ?? this.usdPrice,
      priceString: priceString ?? this.priceString,
      currencyCode: currencyCode ?? this.currencyCode,
      currencySymbol: currencySymbol ?? this.currencySymbol,
      period: period ?? this.period,
      introPrice: introPrice ?? this.introPrice,
      introPriceString: introPriceString ?? this.introPriceString,
      introPeriod: introPeriod ?? this.introPeriod,
      raw: raw ?? this.raw,
    );
  }

  @override
  int get hashCode => Object.hash(
        id,
        plan,
        type,
        title,
        description,
        price,
        usdPrice,
        priceString,
        currencyCode,
        currencySymbol,
        period,
        introPrice,
        introPriceString,
        introPeriod,
        raw,
      );

  @override
  bool operator ==(Object other) {
    return other is InAppPurchaseProduct &&
        other.id == id &&
        other.plan == plan &&
        other.type == type &&
        other.title == title &&
        other.description == description &&
        other.price == price &&
        other.usdPrice == usdPrice &&
        other.priceString == priceString &&
        other.currencyCode == currencyCode &&
        other.currencySymbol == currencySymbol &&
        other.period == period &&
        other.introPrice == introPrice &&
        other.introPriceString == introPriceString &&
        other.introPeriod == introPeriod &&
        other.raw == raw;
  }

  @override
  String toString() => "$InAppPurchaseProduct#$hashCode($id)";
}

class InAppPurchaseOffering {
  final String id;
  final List<InAppPurchaseProduct> products;
  final Map<String, dynamic> configs;

  bool get isEmpty => products.isEmpty;

  const InAppPurchaseOffering.empty()
      : id = '',
        products = const [],
        configs = const {};

  const InAppPurchaseOffering({
    this.id = '',
    this.products = const [],
    this.configs = const {},
  });

  @override
  int get hashCode => id.hashCode ^ products.hashCode ^ configs.hashCode;

  @override
  bool operator ==(Object other) {
    return other is InAppPurchaseOffering &&
        other.id == id &&
        other.products == products &&
        other.configs == configs;
  }

  @override
  String toString() {
    return "$InAppPurchaseOffering#$hashCode(id: $id, packages: $products, configs: $configs)";
  }
}
