import 'dart:async';
import 'dart:developer' as dev;
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'configs.dart';
import 'delegate.dart';
import 'offering.dart';
import 'paywall.dart';
import 'purchase_result.dart';

const _kLogger = "IN_APP_PURCHASER";

const kPurchaserRtlLocales = [
  "ar",
  "arc",
  "dv",
  "fa",
  "ha",
  "he",
  "khw",
  "ks",
  "ku",
  "ps",
  "sd",
  "ug",
  "ur",
  "yi"
];

enum InAppPurchaseState {
  none,
  running,
  done,
  pending,
  cancel,
  failed,
  exist,
  invalid,
  empty;

  bool get isRunning => this == running;

  bool get isDone => this == done;

  bool get isExist => this == exist;

  bool get isPending => this == pending;

  bool get isCancelled => this == cancel;

  bool get isFailed => this == failed;

  bool get isInvalid => this == invalid;

  bool get isEmpty => this == empty;
}

class InAppPurchaser extends ChangeNotifier {
  /// --------------------------------------------------------------------------
  /// INIT START
  /// --------------------------------------------------------------------------

  final bool logEnabled;
  final bool logThrowEnabled;
  final bool rtlSupported;

  final InAppPurchaseDelegate _delegate;
  final InAppPurchaseConfigDelegate? configDelegate;
  final List<String> _rltLanguages;

  bool _adEnabled = false;
  bool _connection = false;
  bool _enabled = true;
  String? _defaultPlacement;
  String? uid;
  Locale? _locale;
  bool? _dark;
  bool _premiumDefault = false;
  List<String> _features = [];
  Map<String, List<int>> _ignorableIndexes = {};
  List<String> _ignorableUsers = [];

  set adEnabled(bool value) => _adEnabled = value;

  set connection(bool value) => _connection = value;

  set dark(bool value) => _dark = value;

  set locale(Locale? value) => _locale = value;

  set placement(String? value) => _defaultPlacement = value;

  set premium(bool value) => _premiumDefault = value;

  InAppPurchaser._({
    required InAppPurchaseDelegate delegate,
    required this.logEnabled,
    bool connection = false,
    this.logThrowEnabled = false,
    this.rtlSupported = true,
    this.configDelegate,
    String? defaultPlacement,
    String? uid,
    bool enabled = true,
    bool premium = false,
    bool adEnabled = false,
    Locale? locale,
    bool? dark,
    List<String>? features,
    Map<String, List<int>>? ignorableIndexes,
    List<String>? ignorableUsers,
    List<String>? rtlLanguages,
  })  : _defaultPlacement = defaultPlacement,
        _connection = connection,
        _delegate = delegate,
        uid = (uid ?? '').isEmpty ? null : uid,
        _locale = locale,
        _dark = dark,
        _enabled = enabled,
        _premiumDefault = premium,
        _adEnabled = adEnabled,
        _rltLanguages = rtlLanguages ?? kPurchaserRtlLocales,
        _features = configDelegate != null && features != null
            ? features.map(configDelegate.formatFeature).toList()
            : features ?? [],
        _ignorableIndexes = configDelegate != null && ignorableIndexes != null
            ? ignorableIndexes.map((k, v) {
                return MapEntry(configDelegate.formatFeature(k), v);
              })
            : ignorableIndexes ?? {},
        _ignorableUsers = ignorableUsers ?? [];

  static InAppPurchaser? iOrNull;

  static InAppPurchaser get i {
    assert(
      iOrNull != null,
      'InAppPurchaser has not been initialised. Call InAppPurchaser.init() before accessing InAppPurchaser.i.',
    );
    return iOrNull!;
  }

  static Future<void> init({
    required InAppPurchaseDelegate delegate,
    InAppPurchaseConfigDelegate? configDelegate,
    bool connection = false,
    bool logEnabled = true,
    bool logThrowEnabled = false,
    bool rtlSupported = true,
    String? uid,
    String? defaultPlacement,
    bool enabled = true,
    bool premium = false,
    bool adEnabled = false,
    Locale? locale,
    bool? dark,
    List<String>? rtlLanguages,
    List<String>? features,
    Map<String, List<int>>? ignorableIndexes,
    List<String>? ignorableUsers,
  }) async {
    final old = iOrNull;
    if (old != null) {
      old._ownsDelegate = !identical(old._delegate, delegate);
      old.dispose();
    }
    _resetStaticState();
    iOrNull = InAppPurchaser._(
      delegate: delegate,
      configDelegate: configDelegate,
      connection: connection,
      logEnabled: logEnabled,
      logThrowEnabled: logThrowEnabled,
      rtlSupported: rtlSupported,
      rtlLanguages: rtlLanguages,
      defaultPlacement: defaultPlacement,
      uid: uid,
      adEnabled: adEnabled,
      enabled: enabled,
      premium: premium,
      locale: locale,
      dark: dark,
      features: features,
      ignorableIndexes: ignorableIndexes,
      ignorableUsers: ignorableUsers,
    );
    await i.configure();
  }

  /// The static notifiers live as long as the app: widgets keep listening to them across re-inits, so they are
  /// reset, never disposed.
  static void _resetStaticState() {
    for (final state in [
      initState,
      profileState,
      adjustSdkState,
      facebookSdkState,
      loginState,
      logoutState,
      loadingState,
      purchasingState,
      restoringState,
    ]) {
      state.value = InAppPurchaseState.none;
    }
    premiumStatus.value = false;
  }

  bool get _alive => identical(iOrNull, this);

  /// False when the next init reuses the delegate: then it isn't disposed with this purchaser.
  bool _ownsDelegate = true;

  void _log(Object? msg, [String? method]) {
    if (!logEnabled) return;
    dev.log(method != null ? "$method: $msg" : msg.toString(), name: _kLogger);
  }

  void notify() => notifyListeners();

  static ValueNotifier<InAppPurchaseState> initState =
      ValueNotifier(InAppPurchaseState.none);

  StreamSubscription? _sub;

  Future<void> configure() async {
    try {
      _log("initializing...");
      initState.value = InAppPurchaseState.running;
      await _delegate.init(uid);
      _log("initialized!");
      initState.value = InAppPurchaseState.done;
      if (_connection) unawaited(_load());
    } catch (e) {
      initState.value = InAppPurchaseState.failed;
      if (logThrowEnabled) throw "initialization error [$e]";
      _log(e, "initialization error");
    }
  }

  Future<void> _load() async {
    // Swapped at once, so two quick reconnects can't leave two subscriptions.
    unawaited(_sub?.cancel());
    _sub = _delegate.stream.listen(
      (data) => _listen(data).catchError((Object e) => _log(e, "stream error")),
      onError: (Object e) => _log(e, "stream error"),
    );
    // A login or logout asked for while offline.
    try {
      if (_pendingLogout) {
        await logout();
      } else if (_pendingLogin != null) {
        await login(_pendingLogin!, isDefaultPremium: _premiumDefault);
      }
    } catch (e) {
      _log(e, "pending account error");
    }
    unawaited(_retry(initProfile));
    if (!kIsWeb && Platform.isIOS) {
      unawaited(_retry(initAdjust));
      unawaited(_retry(initFacebookSdk));
    }
    await fetchAll();
  }

  static void changeConnection(bool connection) {
    if (iOrNull == null) return;
    if (i._connection == connection) return;
    i._connection = connection;
    if (i._connection) {
      unawaited(i._load());
    } else {
      i._sub?.cancel();
      i.notify();
    }
  }

  static ValueNotifier<InAppPurchaseState> profileState =
      ValueNotifier(InAppPurchaseState.none);

  Future<bool> initProfile() async {
    try {
      if (!i._connection) throw "No internet";
      _log("profile initializing...");
      profileState.value = InAppPurchaseState.running;
      final fetchedProfile = await _delegate.profile(null);
      profile = fetchedProfile;
      await _check(fetchedProfile);
      _log("profile initialized!");
      profileState.value = InAppPurchaseState.done;
      return true;
    } catch (e) {
      profileState.value = InAppPurchaseState.failed;
      if (logThrowEnabled) throw "profile initialization error [$e]";
      _log(e, "profile initialization error");
      return false;
    }
  }

  static ValueNotifier<InAppPurchaseState> adjustSdkState =
      ValueNotifier(InAppPurchaseState.none);

  Future<bool> initAdjust() async {
    try {
      if (!i._connection) throw "No internet";
      _log("adjust sdk initializing...");
      adjustSdkState.value = InAppPurchaseState.running;
      await _delegate.initAdjustSdk();
      i.configDelegate?.sdkLoaded('adjust');
      _log("adjust sdk initialized!");
      adjustSdkState.value = InAppPurchaseState.done;
      return true;
    } catch (e) {
      adjustSdkState.value = InAppPurchaseState.failed;
      if (logThrowEnabled) throw "adjust sdk initialization error [$e]";
      _log(e, "adjust sdk initialization error");
      return false;
    }
  }

  static ValueNotifier<InAppPurchaseState> facebookSdkState =
      ValueNotifier(InAppPurchaseState.none);

  Future<bool> initFacebookSdk() async {
    try {
      if (!i._connection) throw "No internet";
      _log("facebook sdk initializing...");
      facebookSdkState.value = InAppPurchaseState.running;
      await _delegate.initFacebookSdk();
      i.configDelegate?.sdkLoaded('facebook');
      _log("facebook sdk initialized!");
      facebookSdkState.value = InAppPurchaseState.done;
      return true;
    } catch (e) {
      facebookSdkState.value = InAppPurchaseState.failed;
      if (logThrowEnabled) throw "facebook sdk initialization error [$e]";
      _log(e, "facebook sdk initialization error");
      return false;
    }
  }

  void _disposeInit() {
    _sub?.cancel();
  }

  /// --------------------------------------------------------------------------
  /// INIT END
  /// --------------------------------------------------------------------------

  /// --------------------------------------------------------------------------
  /// EMITTER START
  /// --------------------------------------------------------------------------

  /// Runs [callback] until it works, up to [attempts] times, waiting longer after each failure; stops when the
  /// connection drops or this purchaser is replaced.
  Future<void> _retry(
    Future<bool> Function() callback, {
    int attempts = 3,
  }) async {
    for (var n = 1; n <= attempts; n++) {
      bool done;
      try {
        done = await callback();
      } catch (_) {
        done = false;
      }
      if (done || n == attempts) return;
      await Future.delayed(Duration(seconds: 5 * n));
      if (!_alive || !_connection) return;
    }
  }

  /// --------------------------------------------------------------------------
  /// EMITTER END
  /// --------------------------------------------------------------------------

  /// --------------------------------------------------------------------------
  /// LOCALIZATION START
  /// --------------------------------------------------------------------------

  Locale get locale => _locale ?? const Locale("en", "US");

  static TextDirection get textDirection {
    if (iOrNull == null) return TextDirection.ltr;
    if (i.rtlSupported && i._rltLanguages.contains(i.locale.languageCode)) {
      return TextDirection.rtl;
    }
    return TextDirection.ltr;
  }

  static void changeLocale(
    Locale? locale, {
    bool notifiable = true,
    bool? stringify,
    bool? stringifyAll,
  }) {
    if (iOrNull == null) return;
    i._locale = locale;
    if (i._paywalls.isNotEmpty) {
      i._paywalls = i._paywalls.map((k, v) {
        return MapEntry(
          k,
          v.localized(
            locale ?? i.locale,
            stringify: stringify,
            stringifyAll: stringifyAll,
          ),
        );
      });
    }
    i.configDelegate?.localeChanged(i.locale);
    if (notifiable) i.notify();
  }

  /// --------------------------------------------------------------------------
  /// LOCALIZATION END
  /// --------------------------------------------------------------------------

  /// --------------------------------------------------------------------------
  /// THEME START
  /// --------------------------------------------------------------------------

  bool get dark => _dark ?? false;

  static void changeTheme(bool? dark, {bool notifiable = true}) {
    if (iOrNull == null) return;
    i._dark = dark;
    if (i._paywalls.isNotEmpty) {
      i._paywalls = i._paywalls.map((k, v) {
        return MapEntry(k, v.themed(dark ?? i.dark));
      });
    }
    i.configDelegate?.themeChanged(i.dark);
    if (notifiable) i.notify();
  }

  /// --------------------------------------------------------------------------
  /// THEME END
  /// --------------------------------------------------------------------------

  /// --------------------------------------------------------------------------
  /// PREMIUM CHECKER START
  /// --------------------------------------------------------------------------

  static ValueNotifier<bool> premiumStatus = ValueNotifier(false);

  InAppPurchaseProfile? profile;

  Future<bool> _check(InAppPurchaseProfile? data) async {
    try {
      _log("checking_premium...");
      if (data != null) profile = data;
      final effectiveData = data ?? await _fetchProfileSilently();
      if (effectiveData == null) {
        _log("no profile: status unchanged", "checking_premium");
        return premiumStatus.value;
      }
      final status = await _checkProfile(effectiveData);
      configDelegate?.saveStoreStatus(status);
      premiumStatus.value = status;
      _watchEnd(effectiveData);
      _log(status, "hasPremium");
      return status;
    } catch (e) {
      if (logThrowEnabled) throw "checking_premium_error [$e]";
      _log(e, "checking_premium_error");
      return false;
    }
  }

  Future<InAppPurchaseProfile?> _fetchProfileSilently() async {
    try {
      final fetched = await _delegate.profile(null);
      profile = fetched;
      return fetched;
    } catch (_) {
      return null;
    }
  }

  Future<void> _listen(InAppPurchaseProfile? data) async {
    await _check(data);
    configDelegate?.statusChanged(isPremiumWithoutAd);
    notify();
  }

  /// When the premium access of the last checked profile ends; `null` with none or without an end.
  DateTime? _endsAt;
  Timer? _endTimer;

  /// A web timer longer than about 24 days fires at once.
  static const _endTimerMax = Duration(days: 1);

  bool get _ended => !(_endsAt?.isAfter(DateTime.now()) ?? true);

  /// The service calls a level active until its profile is fetched again, so its end is looked at here too. A grace
  /// period has no end of its own here: the service ends it.
  static bool _isOn(InAppPurchaseAccessLevel level) {
    if (!level.isActive) return false;
    if (level.isLifetime || level.isInGracePeriod) return true;
    return level.expiresAt?.isAfter(DateTime.now()) ?? true;
  }

  void _watchEnd(InAppPurchaseProfile? data) {
    _endsAt = null;
    final levels = data?.accessLevels.values.where(_isOn) ?? const [];
    for (final level in levels) {
      final end = level.expiresAt;
      if (end == null || level.isLifetime || level.isInGracePeriod) {
        _endsAt = null;
        break;
      }
      if (_endsAt?.isBefore(end) ?? true) _endsAt = end;
    }
    _startEndTimer();
  }

  void _startEndTimer() {
    _endTimer?.cancel();
    final end = _endsAt;
    if (end == null || !_alive) return;
    final left = end.difference(DateTime.now());
    _endTimer = Timer(left < _endTimerMax ? left : _endTimerMax, () {
      if (_ended) {
        unawaited(_end());
      } else {
        _startEndTimer();
      }
    });
  }

  /// The premium access has ended with nothing said by the service: it stops now, and the service is asked whether it
  /// was renewed.
  Future<void> _end() async {
    if (!_alive) return;
    _log("ended", "hasPremium");
    configDelegate?.saveStoreStatus(false);
    premiumStatus.value = false;
    configDelegate?.statusChanged(isPremiumWithoutAd);
    notify();
    try {
      await refresh(fresh: true);
    } catch (e) {
      _log(e, "refresh after end error");
    }
  }

  bool get premium => isPremiumWithoutAd;

  static bool get isPremium => isPremiumUser();

  static bool get isPremiumWithoutAd => isPremiumUser(withAd: false);

  static bool isPremiumUser({String? uid, bool? withAd}) {
    if (iOrNull == null) return false;
    if (!i._enabled) return true;
    if ((withAd ?? true) && i._adEnabled) return true;
    if (i._premiumDefault) return true;
    if (premiumStatus.value && !i._ended) return true;
    if ((uid ?? i.uid ?? '').isNotEmpty &&
        i._ignorableUsers.contains(uid ?? i.uid)) {
      return true;
    }
    if (!i._connection) return i.configDelegate?.offlineStatus ?? false;
    if (i._ended) return false;
    return i.configDelegate?.cachedStatus ?? false;
  }

  static bool isPremiumFeature(
    String feature, [
    int? ignoreIndex,
    String? uid,
    bool? withAd,
  ]) {
    if (iOrNull == null) return false;
    final f = i.configDelegate?.formatFeature(feature) ?? feature;
    if (isPremiumUser(uid: uid ?? i.uid, withAd: withAd)) return false;
    if (i._features.isEmpty || !i._features.contains(f)) return false;
    if ((i._ignorableIndexes[f] ?? []).contains(ignoreIndex)) {
      return false;
    }
    return true;
  }

  Future<bool> _checkProfile(InAppPurchaseProfile data) async {
    if (data.accessLevels.isEmpty) return false;
    return data.accessLevels.values.any(_isOn);
  }

  static Future<bool> check([InAppPurchaseProfile? data]) async {
    if (iOrNull == null) return false;
    final effectiveData = data ?? i.profile ?? await i._fetchProfileSilently();
    if (effectiveData == null) return false;
    return i._checkProfile(effectiveData);
  }

  static void enabled(bool value, {bool notifiable = true}) {
    if (iOrNull == null) return;
    i._enabled = value;
    i.configDelegate?.statusChanged(isPremiumWithoutAd);
    if (notifiable) i.notify();
  }

  static void setUid(String? uid, {bool notifiable = true}) {
    if (iOrNull == null) return;
    if ((uid ?? '').isEmpty) return;
    i.uid = uid;
    i.configDelegate?.statusChanged(isPremiumWithoutAd);
    if (notifiable) i.notify();
  }

  static void setFeatures(List<String> features, {bool notifiable = true}) {
    if (iOrNull == null) return;
    if (i.configDelegate == null) {
      i._features = features;
    } else {
      i._features = features.map(i.configDelegate!.formatFeature).toList();
    }
    if (notifiable) i.notify();
  }

  static void setIgnorableUsers(List<String> uids, {bool notifiable = true}) {
    if (iOrNull == null) return;
    i._ignorableUsers = uids;
    i.configDelegate?.statusChanged(isPremiumWithoutAd);
    if (notifiable) i.notify();
  }

  static void setIgnorableFeatureIndexes(
    String feature,
    List<int> indexes, {
    bool notifiable = true,
  }) {
    if (iOrNull == null) return;
    final f = i.configDelegate?.formatFeature(feature) ?? feature;
    if (indexes.isEmpty) {
      i._ignorableIndexes.remove(f);
    } else {
      i._ignorableIndexes[f] = indexes;
    }
    if (notifiable) i.notify();
  }

  static void setIgnorableMappedFeatureIndexes(
    Map<String, List<int>> indexes, {
    bool notifiable = true,
  }) {
    if (iOrNull == null) return;
    if (i.configDelegate != null) {
      i._ignorableIndexes = indexes.map((k, v) {
        return MapEntry(i.configDelegate!.formatFeature(k), v);
      });
    } else {
      i._ignorableIndexes = indexes;
    }
    if (notifiable) i.notify();
  }

  static void setPremiumStatus(bool status, {bool notifiable = true}) {
    if (iOrNull == null) return;
    i._premiumDefault = status;
    i.configDelegate?.statusChanged(isPremiumWithoutAd);
    if (notifiable) i.notify();
  }

  static void open(
    BuildContext context,
    VoidCallback onApproved, {
    ValueChanged<bool>? onLoading,
    ValueChanged<String>? onError,
    bool force = false,
    String? uid,
    String? feature,
    int? index,
  }) {
    if (iOrNull?.configDelegate == null) return;
    if (!force) {
      if (isPremiumWithoutAd) {
        return onApproved();
      }
      if (feature != null && !isPremiumFeature(feature, index, uid, false)) {
        return onApproved();
      }
    }
    if (i._adEnabled) {
      return i.configDelegate!.showAd(
        context,
        onApproved,
        onLoading: onLoading,
        onError: onError,
      );
    }
    i.configDelegate!.openPaywall(context, onApproved);
  }

  static ValueNotifier<InAppPurchaseState> loginState =
      ValueNotifier(InAppPurchaseState.none);

  String? _pendingLogin;
  bool _pendingLogout = false;

  static Future<void> login(String uid, {bool isDefaultPremium = false}) async {
    if (iOrNull == null || uid.isEmpty) return;
    i._pendingLogout = false;
    try {
      if (!i._connection) {
        // Done when the connection comes back.
        i._pendingLogin = uid;
        i._premiumDefault = isDefaultPremium;
        i.uid = uid;
        throw "No internet";
      }
      i._log("logging...");
      loginState.value = InAppPurchaseState.running;
      await i._delegate.login(uid);
      i._pendingLogin = null;
      i._premiumDefault = isDefaultPremium;
      i.uid = uid;
      await i._check(null);
      i.configDelegate?.statusChanged(isPremiumWithoutAd);
      i.configDelegate?.loggedIn();
      i._log("loggedIn");
      loginState.value = InAppPurchaseState.done;
    } catch (e) {
      loginState.value = InAppPurchaseState.failed;
      if (i.logThrowEnabled) throw "logging_failed [$e]";
      i._log(e, "logging_failed");
    }
    i.notify();
  }

  static ValueNotifier<InAppPurchaseState> logoutState =
      ValueNotifier(InAppPurchaseState.none);

  static Future<void> logout() async {
    if (iOrNull == null) return;
    i._pendingLogin = null;
    try {
      if (!i._connection) {
        // Done when the connection comes back; this phone stops being premium now.
        i._pendingLogout = true;
        i._clearUser();
        throw "No internet";
      }
      i._log("logging_out...");
      logoutState.value = InAppPurchaseState.running;
      await i._delegate.logout();
      i._pendingLogout = false;
      i._clearUser();
      i.configDelegate?.loggedOut();
      i._log("loggedOut");
      logoutState.value = InAppPurchaseState.done;
    } catch (e) {
      logoutState.value = InAppPurchaseState.failed;
      if (i.logThrowEnabled) throw "logged_out_failed [$e]";
      i._log(e, "logged_out_failed");
    }
    i.notify();
  }

  void _clearUser() {
    profile = null;
    _premiumDefault = false;
    premiumStatus.value = false;
    _watchEnd(null);
    uid = null;
    configDelegate?.saveStoreStatus(false);
    configDelegate?.statusChanged(isPremiumWithoutAd);
  }

  /// --------------------------------------------------------------------------
  /// PREMIUM CHECKER END
  /// --------------------------------------------------------------------------

  /// --------------------------------------------------------------------------
  /// OFFERING START
  /// --------------------------------------------------------------------------

  final Map<String, InAppPurchaseOffering> _offerings = {};
  Map<String, Paywall> _paywalls = {};
  final Map<String, ValueNotifier<InAppPurchaseState>> _fetchingStates = {};

  Map<String, Paywall> get paywalls => _paywalls;

  Future<bool> _fetch(
    String placement, [
    bool loader = false,
  ]) async {
    if (!i._connection) return false;
    final state = fetchingState(placement);
    try {
      _log("offering fetching...");
      state.value = InAppPurchaseState.running;
      if (loader) loadingState.value = InAppPurchaseState.running;
      final result = await _delegate.offering(placement);
      if (result.isEmpty) {
        _log("Not found!", "offering error");
        state.value = InAppPurchaseState.failed;
        if (loader) loadingState.value = InAppPurchaseState.failed;
        i.configDelegate?.paywallLoaded(placement);
        return false;
      }
      _offerings[placement] = result;
      _paywalls[placement] =
          Paywall.fromOffering(result, dark: dark).localized(locale);
      i.configDelegate?.paywallLoaded(placement);
      _log("offering fetched");
      state.value = InAppPurchaseState.done;
      if (loader) loadingState.value = InAppPurchaseState.done;
      return true;
    } catch (e) {
      state.value = InAppPurchaseState.failed;
      if (loader) loadingState.value = InAppPurchaseState.failed;
      if (logThrowEnabled) throw "offering error [$e]";
      _log(e, "offering error");
      return false;
    }
  }

  static Future<void> fetch(
    String placement, {
    bool notifiable = true,
    bool loader = false,
  }) async {
    if (iOrNull == null) return;
    if (!i._connection) return;
    await i._retry(() => i._fetch(placement, loader));
    if (notifiable) i.notify();
  }

  static ValueNotifier<InAppPurchaseState> loadingState =
      ValueNotifier(InAppPurchaseState.none);

  static Future<void> fetchAll({bool notifiable = true}) async {
    if (iOrNull == null) return;
    if (!i._connection) return;
    await Future.wait(
      i._delegate.placements
          .map((e) => fetch(e, notifiable: false, loader: true)),
    );
    i.configDelegate?.paywallsLoaded(i._delegate.placements.toList());
    if (notifiable) i.notify();
  }

  String? _placement;
  String? _previousPlacement;

  String get placement {
    return _placement ??
        _defaultPlacement ??
        _delegate.placements.firstOrNull ??
        'default';
  }

  static String? get placementId => iOrNull?.placement;

  static InAppPurchaseOffering? offering([String? placement]) {
    if (iOrNull == null) return null;
    return i._offerings[placement ?? i.placement];
  }

  static T parseConfig<T extends Object?>(Object? value, T defaultValue) {
    if (iOrNull == null) return defaultValue;
    return i.configDelegate?.parse(value, defaultValue) ?? defaultValue;
  }

  static Paywall? paywall([String? placement]) {
    if (iOrNull == null) return null;
    return i._paywalls[placement ?? i.placement];
  }

  static InAppPurchaseProduct? productAt(int index, [String? placement]) {
    if (iOrNull == null) return null;
    return products(placement).elementAtOrNull(index);
  }

  static List<InAppPurchaseProduct> products([String? placement]) {
    if (iOrNull == null) return [];
    return offering(placement)?.products ?? [];
  }

  static ValueNotifier<InAppPurchaseState> get fetchingDefaultState {
    if (iOrNull == null) return ValueNotifier(InAppPurchaseState.none);
    return fetchingState(i.placement);
  }

  static ValueNotifier<InAppPurchaseState> fetchingState([String? placement]) {
    if (iOrNull == null) return ValueNotifier(InAppPurchaseState.none);
    return i._fetchingStates[placement ?? i.placement] ??= ValueNotifier(
      InAppPurchaseState.none,
    );
  }

  static void changePlacement(String? placement, {bool notifiable = true}) {
    if (iOrNull == null) return;
    i._previousPlacement = i._placement;
    i._placement = placement;
    if (i._connection &&
        placement != null &&
        !i._offerings.containsKey(placement)) {
      fetch(placement, notifiable: notifiable, loader: true);
    }
    i.configDelegate?.paywallChanged(i.placement);
    if (notifiable) i.notify();
  }

  static void switchPreviousPlacement({bool notifiable = true}) {
    if (iOrNull == null) return;
    changePlacement(i._previousPlacement, notifiable: notifiable);
  }

  static void switchDefaultPlacement({bool notifiable = true}) {
    changePlacement(null, notifiable: notifiable);
  }

  void _disposeOffering() {
    for (var state in _fetchingStates.values) {
      state.dispose();
    }
  }

  /// --------------------------------------------------------------------------
  /// OFFERING END
  /// --------------------------------------------------------------------------

  /// --------------------------------------------------------------------------
  /// PURCHASE AND RESTORE START
  /// --------------------------------------------------------------------------

  static ValueNotifier<InAppPurchaseState> purchasingState =
      ValueNotifier(InAppPurchaseState.none);

  static Future<InAppPurchaseResult> purchase(
    InAppPurchaseProduct product, {
    bool force = false,
  }) async {
    if (iOrNull == null) return InAppPurchaseResultFailed();
    try {
      if (!force && product.type.isSubscription && isPremiumWithoutAd) {
        i._log("purchasing_failed: already purchased");
        purchasingState.value = InAppPurchaseState.exist;
        i.configDelegate?.statusChanged(true);
        return InAppPurchaseResultAlreadyPurchased(
          product: product,
          profile: i.profile,
        );
      }
      i._log("purchasing...");
      if (product.raw == null) {
        i._log("purchasing_failed: nullable product");
        purchasingState.value = InAppPurchaseState.invalid;
        return InAppPurchaseResultInvalid();
      }
      purchasingState.value = InAppPurchaseState.running;
      final data = await i._delegate.purchase(product);
      if (data is InAppPurchaseResultSuccess) {
        final status = await i._check(data.profile);
        i._log(status, "purchased");
        purchasingState.value = InAppPurchaseState.done;
        i.notify();
        i.configDelegate?.statusChanged(isPremiumWithoutAd);
        i.configDelegate?.purchased(
          InAppPurchaseResultSuccess(
            product: data.product,
            profile: i.profile ?? data.profile,
            jwsTransaction: data.jwsTransaction,
          ),
        );
      } else if (data is InAppPurchaseResultPending) {
        i._log("purchase_pending");
        purchasingState.value = InAppPurchaseState.pending;
      } else if (data is InAppPurchaseResultUserCancelled) {
        i._log("purchasing_cancelled");
        purchasingState.value = InAppPurchaseState.cancel;
      } else {
        i._log("purchase_failed");
        purchasingState.value = InAppPurchaseState.failed;
      }
      return data;
    } catch (e) {
      purchasingState.value = InAppPurchaseState.failed;
      if (i.logThrowEnabled) throw "purchasing error [$e]";
      i._log(e, "purchasing error");
      return InAppPurchaseResultFailed();
    }
  }

  static Future<InAppPurchaseResult> purchaseAt(
    int index, {
    String? placement,
    bool force = false,
  }) async {
    if (iOrNull == null) return InAppPurchaseResultFailed();
    i._log("purchasing_at[$index]");
    placement ??= i.placement;
    if (placement.isEmpty) {
      i._log("purchasing_failed: invalid placement");
      purchasingState.value = InAppPurchaseState.invalid;
      return InAppPurchaseResultInvalid();
    }
    final products = i.paywalls[placement]?.products;
    if (products == null || products.isEmpty) {
      i._log("purchasing_failed: products is empty!");
      purchasingState.value = InAppPurchaseState.empty;
      return InAppPurchaseResultInvalid();
    }
    final product = products.elementAtOrNull(index);
    if (product == null) {
      i._log("purchasing_failed: invalid product or index");
      purchasingState.value = InAppPurchaseState.invalid;
      return InAppPurchaseResultInvalid();
    }
    return purchase(
      product.product.copyWith(usdPrice: product.usdPrice),
      force: force,
    );
  }

  static ValueNotifier<InAppPurchaseState> restoringState =
      ValueNotifier(InAppPurchaseState.none);

  static Future<InAppPurchaseProfile?> restore([bool silent = false]) async {
    if (iOrNull == null) return null;
    try {
      i._log("restoring...");
      if (!silent) restoringState.value = InAppPurchaseState.running;
      final data = await i._delegate.restore();
      final status = await i._check(data);
      i.configDelegate?.statusChanged(isPremiumWithoutAd);
      final resolvedProfile = data ?? i.profile;
      if (resolvedProfile != null) i.configDelegate?.restored(resolvedProfile);
      i._log(status, "restored");
      if (!silent) {
        // From the store's answer: not premium given by config or ads.
        if (status) {
          restoringState.value = InAppPurchaseState.exist;
        } else {
          restoringState.value = InAppPurchaseState.empty;
        }
      }
      i.notify();
      return resolvedProfile;
    } catch (e) {
      if (!silent) restoringState.value = InAppPurchaseState.failed;
      if (i.logThrowEnabled) throw "restoring error [$e]";
      i._log(e, "restoring error");
      return null;
    }
  }

  /// --------------------------------------------------------------------------
  /// ACCOUNT START
  /// --------------------------------------------------------------------------

  /// Fetches the profile again and updates the premium status (e.g. when the app comes back to the foreground).
  /// With [fresh], the service's cached profile is dropped first, so changes made outside the app show too.
  static Future<bool> refresh({bool notifiable = true, bool fresh = false}) async {
    if (iOrNull == null || !i._connection) return isPremiumWithoutAd;
    if (fresh) await i._delegate.invalidate();
    await i._check(null);
    i.configDelegate?.statusChanged(isPremiumWithoutAd);
    if (notifiable) i.notify();
    return isPremiumWithoutAd;
  }

  /// Sends the store's purchases to the service without the store's sign-in prompt (unlike [restore]).
  static Future<void> sync() async {
    if (iOrNull == null || !i._connection) return;
    try {
      await i._delegate.sync();
      await refresh();
    } catch (e) {
      if (i.logThrowEnabled) throw "syncing error [$e]";
      i._log(e, "syncing error");
    }
  }

  /// Whether this device can make payments (e.g. not blocked by parental controls).
  static Future<bool> canMakePayments() async {
    if (iOrNull == null) return false;
    try {
      return await i._delegate.canMakePayments();
    } catch (e) {
      i._log(e, "can_make_payments error");
      return false;
    }
  }

  /// Where the user manages or cancels their subscription, if the service knows it.
  static Future<Uri?> managementUrl() async {
    if (iOrNull == null || !i._connection) return null;
    try {
      return await i._delegate.managementUrl();
    } catch (e) {
      i._log(e, "management_url error");
      return null;
    }
  }

  /// Shows the store's sheet for redeeming an offer code (iOS only).
  static Future<void> presentCodeRedemption() async {
    if (iOrNull == null || kIsWeb || !Platform.isIOS) return;
    try {
      await i._delegate.presentCodeRedemption();
    } catch (e) {
      i._log(e, "code_redemption error");
    }
  }

  /// Sets attributes on the service's user (e.g. email, display name); a `null` value removes one.
  static Future<void> setAttributes(Map<String, String?> attributes) async {
    if (iOrNull == null || attributes.isEmpty) return;
    try {
      await i._delegate.setAttributes(attributes);
    } catch (e) {
      i._log(e, "attributes error");
    }
  }

  /// The active access level that ends last, or `null` with none.
  static InAppPurchaseAccessLevel? get activeAccessLevel {
    final levels =
        iOrNull?.profile?.accessLevels.values.where(_isOn).toList();
    if (levels == null || levels.isEmpty) return null;
    levels.sort((a, b) {
      if (a.isLifetime != b.isLifetime) return a.isLifetime ? 1 : -1;
      final x = a.expiresAt ?? DateTime(9999);
      final y = b.expiresAt ?? DateTime(9999);
      return x.compareTo(y);
    });
    return levels.last;
  }

  /// When the premium access ends; `null` with none or for life.
  static DateTime? get expiresAt => activeAccessLevel?.expiresAt;

  /// Whether the premium access renews by itself.
  static bool get willRenew => activeAccessLevel?.willRenew ?? false;

  /// The store's id of the product giving the premium access.
  static String? get activeProductId => activeAccessLevel?.vendorProductId;

  /// --------------------------------------------------------------------------
  /// ACCOUNT END
  /// --------------------------------------------------------------------------

  /// --------------------------------------------------------------------------
  /// PURCHASE AND RESTORE END
  /// --------------------------------------------------------------------------

  @override
  void dispose() {
    _endTimer?.cancel();
    _disposeInit();
    _disposeOffering();
    if (_ownsDelegate) _delegate.dispose();
    super.dispose();
  }
}
