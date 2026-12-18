// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

@TestOn('mac-os')
@Timeout(Duration(minutes: 5))
library;

import 'package:swiftgen/swiftgen.dart';
import 'package:test/test.dart';

import 'util.dart';

void main() {
  test('StoreKit bindings', () async {
    // Generic types are not supported yet:
    // https://github.com/dart-lang/native/issues/3920
    const genericTypes = {
      'VerificationResult',
      'VerificationResult.VerificationError',
    };

    // Properties referencing generic types (`VerificationResult<T>`, see
    // https://github.com/dart-lang/native/issues/3920), nested Foundation /
    // StoreKit types that lose outer qualification (`Locale.Currency`,
    // `Decimal.FormatStyle.Currency`, `Date.ComponentsFormatStyle`,
    // `Product.SubscriptionInfo.*`, see
    // https://github.com/dart-lang/native/issues/1931), or
    // `SKProductDiscount.Type` (Swift metatype keyword collision).
    const excludedProperties = <String, Set<String>>{
      'SKProductDiscount': {'type'},
      'Storefront': {'currency'},
      'Transaction': {
        'currency',
        'billingPlanType',
        'subscriptionStatus',
        'environment',
      },
      'AppTransaction': {'shared', 'environment', 'originalPlatform'},
      'Product': {
        'latestTransaction',
        'currentEntitlement',
        'priceFormatStyle',
        'subscriptionPeriodFormatStyle',
        'subscriptionPeriodUnitFormatStyle',
      },
    };

    // Methods referencing generic `VerificationResult<T>` (see
    // https://github.com/dart-lang/native/issues/3920), doubly-nested types
    // (`Product.SubscriptionInfo.BillingPlanType`,
    // `Product.SubscriptionOffer.Signature`, see
    // https://github.com/dart-lang/native/issues/1931), or returning `Self`
    // (`instancetype`) without wrapping it in the wrapper class.
    const excludedMethods = <String, Set<String>>{
      'SKPaymentQueue': {'`default`'},
      'SKProductStorePromotionController': {'`default`'},
      'AppTransaction': {'refresh'},
      'Transaction': {'currentEntitlement', 'latest'},
      'Product.PurchaseOption': {'billingPlanType', 'promotionalOffer'},
    };

    void excludeCompound(Compound node) {
      final name = qualifiedName(node);
      if (genericTypes.contains(name) ||
          // Backtick-escaped `Type` enum collides with Swift's `.Type`
          // metatype.
          name == 'SKProductDiscount.`Type`' ||
          // Both `AdvancedCommerceProduct.PurchaseOption` and
          // `Product.PurchaseOption` emit `@interface PurchaseOptionWrapper`
          // in Objective-C, causing a duplicate interface error in clang:
          // https://github.com/dart-lang/native/issues/2087
          name == 'AdvancedCommerceProduct' ||
          name == 'AdvancedCommerceProduct.PurchaseOption') {
        node.isIncluded = false;
      }
    }

    await generateAndVerifyAppleFramework(
      module: 'StoreKit',
      visitor: Visitor(
        swiftClass: excludeCompound,
        struct: (node) {
          excludeCompound(node);
          // OptionSet/SetAlgebra extension methods take `Self` as a
          // parameter, which Swift rejects as covariant `Self` in a class.
          if (node.originalName == 'SKCloudServiceCapability') {
            node.includeExtensions = false;
          }
        },
        enumClass: excludeCompound,
        property: (node) {
          // Extension on SKError redeclares `errorDomain` and emits duplicate
          // `errorCode` properties:
          // https://github.com/dart-lang/native/issues/3921
          if (node.parent case final Extension ext
              when ext.extendedType.originalName == 'SKError' &&
                  (node.originalName == 'errorDomain' ||
                      node.originalName == 'errorCode')) {
            node.isIncluded = false;
            return;
          }

          if (excludedProperties[ownerName(node.parent)]?.contains(
                node.originalName,
              ) ??
              false) {
            node.isIncluded = false;
          }
        },
        method: (node) {
          if (excludedMethods[ownerName(node.parent)]?.contains(
                node.originalName,
              ) ??
              false) {
            node.isIncluded = false;
          }
        },
        enumCase: (node) {
          // Associated value uses generic `VerificationResult<Transaction>`:
          // https://github.com/dart-lang/native/issues/3920
          if (qualifiedName(node.parent) == 'Product.PurchaseResult' &&
              node.originalName == 'success') {
            node.isIncluded = false;
          }
        },
      ),
      expectedSymbols: const [
        'ProductWrapper',
        'TransactionWrapper',
        'StorefrontWrapper',
        'AppTransactionWrapper',
        'StoreKitErrorWrapper',
        'SKProductWrapper',
        'SKPaymentWrapper',
        'SKPaymentQueueWrapper',
        'SKErrorWrapper',
        'GlobalsWrapper',
      ],
    );
  });
}
