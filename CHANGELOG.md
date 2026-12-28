## 2.4.2

* Fixed: premium stayed on after the subscription's end while the app was open, so buying it again answered "already
  purchased" without asking the store. An access level now counts only until its `expiresAt` (a grace period and a
  lifetime still count); when it passes, listeners are told and the service is asked once whether it was renewed.

## 2.4.1

* Added: `refresh(fresh: true)` drops the service's cached profile first (the delegate's new `invalidate`), so a
  cancel, refund or expiry made outside the app shows on the next refresh.

## 2.4.0

* Fixed: a fetch waited 5 s after loading, and a placement once loaded could never be fetched again; a failed
  load is now retried a few times instead.
* Fixed: logout (and a logout while offline) clears the cached premium status, so the next account on the phone
  isn't premium; login updates it; a login or logout while offline is done when the connection comes back.
* Fixed: re-init no longer disposes the static state notifiers widgets listen to; the delegate is disposed.
* Fixed: purchase, purchaseAt and restore before init; restore's result from the store, not config; a placement
  change while offline; no placements; a fetched paywall now in the current language; stream errors.
* Fixed: `formatZeros` turned "100" into "1"; `PaywallBuilder` kept the initial paywall on a new placement;
  `InAppPurchaseProvider` started offline (new `connection`, default true).
* Fixed: `FontWeight.index` deprecation.
* Added: `InAppPurchaseProduct.type` (subscription, consumable, non-consumable; only subscriptions are refused
  when already premium), `title`, `period`, `introPrice`, `introPriceString`, `introPeriod`, `hasFreeTrial`.
* Added: `InAppPurchaser.refresh`, `sync`, `canMakePayments`, `managementUrl`, `presentCodeRedemption`,
  `setAttributes`, `activeAccessLevel`, `expiresAt`, `willRenew`, `activeProductId`, with delegate methods that
  have defaults, so existing delegates keep working.
* Example: RevenueCat on purchases_flutter 10, with the new fields and methods.

## 2.3.1
## 2.3.0

* Improve and code optimization

## 2.2.6

* Purchaser improve to purchase

## 2.2.5

* Saved premium status bug fixed

## 2.2.4+1

## 2.2.4

* AdMode support to use premium access

## 2.2.4-alpha2

* Improve lock builder widget

## 2.2.3

* Improve InAppPurchaser

## 2.2.2

* Config delegate improved

## 2.2.1

* Config delegate improved

## 2.2.0

* Offline status and cached status supports

## 2.1.19

* ConfigDelegate improved
* connection management support

## 2.1.18

* Repurchase mode support
* Improve lock widget
* Usd price support

## 2.1.17

* Uid empty check

## 2.1.16

* Improve PaywallLockBuilder

## 2.1.15

* Feature formating support
* Improve InAppPurchaser and widgets

## 2.1.14

* Improve InAppPurchaser and widgets

## 2.1.13

* Improve Paywall Widgets

## 2.1.12

* Paywall initialization status supported

## 2.1.11

* Paywall and Purchaser improved

## 2.1.10

* Paywall improved

## 2.1.9

* PaywallPosition improved

## 2.1.8

* TextDirectionality support

## 2.1.7

* Initialization improved

## 2.1.6

* Stringify improved

## 2.1.5

* Stringify support both side

## 2.1.4

* Improve PaywallDecoratedBox with [center, fitted, flex, overflow] configs

## 2.1.3

* Create PaywallTextButtonContent
* Add blurStyle and textButtons in paywall
* Improve StyleParser to convert to json data
* Improve PaywallDecoratedBox
* Improve PaywallLocalizedContent to create instance raw or localized

## 2.1.2

* PaywallProduct configs delegate improved

## 2.1.1

* PaywallProduct dictionary improved

## 2.1.0

* Reuse and reduction code

## 2.0.26

* Localization supported
* Price formating supported

## 2.0.25

* Add enabled, setUid functions

## 2.0.24

* Add localized contents [price]
* Filter unnecessary price zeros [ex. 1.304 => 1.3, 4.00 => 4, 54.4783 => 54.48]
* Rename currency reference
  name [{CURRENCY_NAME} => {CURRENCY_CODE}, {CURRENCY_SIGN} => {CURRENCY_SYMBOL}]
* Improved Restore purchase status [restoredAvailable => exist, restoredUnavailable => empty]

## 2.0.23

* Remove InAppPurchasePaywallText widget

## 2.0.22

* Improve paywall configs

## 2.0.21

* InAppPurchasePaywallState parsing bug fixed
* InAppPurchasePaywall parseable

## 2.0.20

* InAppPurchasePaywallState parsing bug fixed

## 2.0.19

* DefaultMode bug fixed

## 2.0.18

* Add defaultMode paywall to manage initial paywall loading
* Paywall resolveWith bug fixed

## 2.0.17

* filter json data for text style and position

## 2.0.16

* filter json data

## 2.0.15

* double infinity bug fix for dart to json conversion

## 2.0.14

* Color code bug fixed to convert as hexCode

## 2.0.13

* Encode bug fixed to convert dart to json

## 2.0.12

* Add product config style

## 2.0.11

* Improve text widget

## 2.0.10

## 2.0.9

## 2.0.8

* Improve paywall config style
* Add Configured text widget
* Add Configured decorated box

## 2.0.7

* Multi-state selected mode supported

## 2.0.6

* Multi-state supported

## 2.0.5

* Add Toggle state for paywall config style

## 2.0.4

* Theme mode supported

## 2.0.3

* Improved paywall config styled position

## 2.0.2

* Improve Paywall config style

## 2.0.1+1

* stable release version