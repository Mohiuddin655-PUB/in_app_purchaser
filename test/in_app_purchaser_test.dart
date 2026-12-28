import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchaser/in_app_purchaser.dart';

class _Store extends InAppPurchaseDelegate {
  InAppPurchaseProfile current = _profile();
  int bought = 0;
  int invalidated = 0;

  @override
  Stream<InAppPurchaseProfile?> get stream => const Stream.empty();

  @override
  Future<void> init(String? uid) async {}

  @override
  Future<void> initAdjustSdk() async {}

  @override
  Future<void> initFacebookSdk() async {}

  @override
  Future<void> login(String uid) async {}

  @override
  Future<void> logout() async {}

  @override
  Future<void> invalidate() async => invalidated++;

  @override
  Future<InAppPurchaseOffering> offering(String placement) async =>
      const InAppPurchaseOffering.empty();

  @override
  Future<InAppPurchaseResult> purchase(InAppPurchaseProduct product) async {
    bought++;
    return InAppPurchaseResultUserCancelled();
  }

  @override
  Future<InAppPurchaseProfile> profile(Object? raw) async => current;

  @override
  Future<InAppPurchaseProfile?> restore() async => current;
}

InAppPurchaseAccessLevel _level({
  Duration? left,
  bool lifetime = false,
  bool grace = false,
}) {
  return InAppPurchaseAccessLevel(
    id: 'premium',
    isActive: true,
    vendorProductId: 'plus',
    store: 'play_store',
    activatedAt: DateTime(2020),
    renewedAt: null,
    expiresAt: left == null ? null : DateTime.now().toUtc().add(left),
    isLifetime: lifetime,
    activeIntroductoryOfferType: null,
    activePromotionalOfferType: null,
    activePromotionalOfferId: null,
    offerId: null,
    willRenew: false,
    isInGracePeriod: grace,
    unsubscribedAt: null,
    billingIssueDetectedAt: null,
    startsAt: null,
    cancellationReason: null,
    isRefund: false,
    isSandbox: true,
    ownershipType: 'purchased',
    productPlanIdentifier: null,
    verification: '',
  );
}

InAppPurchaseProfile _profile([List<InAppPurchaseAccessLevel> levels = const []]) {
  return InAppPurchaseProfile(
    profileId: 'user',
    customAttributes: const {},
    accessLevels: {for (var n = 0; n < levels.length; n++) '$n': levels[n]},
    subscriptions: const {},
    nonSubscriptions: const {},
    isTestUser: true,
  );
}

InAppPurchaseProduct _product(InAppPurchaseProductType type) =>
    InAppPurchaseProduct(id: type.name, type: type, raw: 'raw');

const _past = Duration(minutes: -1);
const _hour = Duration(hours: 1);
const _soon = Duration(milliseconds: 300);

void main() {
  late _Store store;

  Future<void> start(List<InAppPurchaseAccessLevel> levels) async {
    store = _Store()..current = _profile(levels);
    await InAppPurchaser.init(delegate: store, connection: true, logEnabled: false);
    await InAppPurchaser.refresh();
  }

  Future<void> later() => Future.delayed(const Duration(milliseconds: 600));

  Future<InAppPurchaseResult> buy(InAppPurchaseProductType type, {bool force = false}) =>
      InAppPurchaser.purchase(_product(type), force: force);

  tearDown(() {
    InAppPurchaser.iOrNull?.dispose();
    InAppPurchaser.iOrNull = null;
  });

  test('an active level counts only until its end', () async {
    await start([_level(left: _hour)]);
    expect(InAppPurchaser.isPremium, isTrue);
    await start([_level(left: _past)]);
    expect(InAppPurchaser.isPremium, isFalse);
    expect(await InAppPurchaser.check(), isFalse);
    expect(InAppPurchaser.activeAccessLevel, isNull);
    await start([_level(left: _past), _level(left: _hour)]);
    expect(InAppPurchaser.isPremium, isTrue);
  });

  test('a lifetime, no end and a grace period count', () async {
    await start([_level()]);
    expect(InAppPurchaser.isPremium, isTrue);
    await start([_level(left: _past, lifetime: true)]);
    expect(InAppPurchaser.isPremium, isTrue);
    await start([_level(left: _past, grace: true)]);
    expect(InAppPurchaser.isPremium, isTrue);
  });

  test('the end passing by itself is told, and the service asked once', () async {
    await start([_level(left: _soon)]);
    final heard = <bool>[];
    void listen() => heard.add(InAppPurchaser.isPremium);
    InAppPurchaser.premiumStatus.addListener(listen);
    var notified = 0;
    InAppPurchaser.i.addListener(() => notified++);
    expect(InAppPurchaser.isPremium, isTrue);
    await later();
    InAppPurchaser.premiumStatus.removeListener(listen);
    expect(heard, [false]);
    expect(notified, greaterThan(0));
    expect(store.invalidated, 1);
    expect(InAppPurchaser.isPremium, isFalse);
  });

  test('renewed at its end: on again', () async {
    await start([_level(left: _soon)]);
    store.current = _profile([_level(left: _hour)]);
    await later();
    expect(store.invalidated, 1);
    expect(InAppPurchaser.isPremium, isTrue);
  });

  test('logged out before the end: nothing is asked', () async {
    await start([_level(left: _soon)]);
    await InAppPurchaser.logout();
    await later();
    expect(store.invalidated, 0);
    expect(InAppPurchaser.isPremium, isFalse);
  });

  test('only a subscription is refused, and only while premium is on', () async {
    await start([_level(left: _hour)]);
    expect(await buy(InAppPurchaseProductType.subscription), isA<InAppPurchaseResultAlreadyPurchased>());
    expect(store.bought, 0);
    await buy(InAppPurchaseProductType.consumable);
    await buy(InAppPurchaseProductType.nonConsumable);
    await buy(InAppPurchaseProductType.subscription, force: true);
    expect(store.bought, 3);
    await start([_level(left: _past)]);
    await buy(InAppPurchaseProductType.subscription);
    expect(store.bought, 1);
  });
}
