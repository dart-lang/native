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
    // `Product.SubscriptionInfo.*`), or `SKProductDiscount.`Type`` (Swift
    // metatype keyword collision).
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
    // `Product.SubscriptionOffer.Signature`), or returning `Self`
    // (`instancetype`) without wrapping it in the wrapper class.
    const excludedMethods = <String, Set<String>>{
      'SKPaymentQueue': {'`default`'},
      'SKProductStorePromotionController': {'`default`'},
      'AppTransaction': {'refresh'},
      'Transaction': {'currentEntitlement', 'latest'},
      'Product.PurchaseOption': {'billingPlanType', 'promotionalOffer'},
    };

    // Error / LocalizedError conformance extensions emit macOS 10.10
    // availability inside newer error types and duplicate declarations.
    const localizedErrorExtensionProperties = {
      'localizedDescription',
      'errorDescription',
      'failureReason',
      'recoverySuggestion',
      'helpAnchor',
    };

    bool shouldIncludeCompound(Compound node) {
      final name = qualifiedName(node);
      if (genericTypes.contains(name)) return false;
      // Backtick-escaped `Type` enum collides with Swift's `.Type` metatype.
      if (name == 'SKProductDiscount.`Type`') return false;
      // Both `AdvancedCommerceProduct.PurchaseOption` and
      // `Product.PurchaseOption` emit `@interface PurchaseOptionWrapper` in
      // Objective-C, causing a duplicate interface error in clang:
      // https://github.com/dart-lang/native/issues/2087
      if (name == 'AdvancedCommerceProduct' ||
          name == 'AdvancedCommerceProduct.PurchaseOption') {
        return false;
      }
      if (hasCaselessEnumAncestor(node)) return false;
      if (hasDoublyNestedTypes(node)) return false;
      return true;
    }

    await generateAndVerifyAppleFramework(
      module: 'StoreKit',
      visitors: [
        Visitor(
          swiftClass: (node) {
            if (shouldIncludeCompound(node)) node.isIncluded = true;
          },
          struct: (node) {
            if (shouldIncludeCompound(node)) {
              node.isIncluded = true;
              // OptionSet/SetAlgebra extension methods take `Self` as a
              // parameter, which Swift rejects as covariant `Self` in a class.
              if (node.originalName == 'SKCloudServiceCapability') {
                node.includeExtensions = false;
              }
            }
          },
          enumClass: (node) {
            if (shouldIncludeCompound(node)) node.isIncluded = true;
          },
          func: (node) => node.isIncluded = true,
          global: (node) => node.isIncluded = true,
          property: (node) {
            // Conflicts with NSObject.description / debugDescription:
            // https://github.com/dart-lang/native/issues/3921
            if (node.originalName == 'description' ||
                node.originalName == 'debugDescription') {
              node.isIncluded = false;
              return;
            }

            if (node.parent case final Extension ext) {
              if (localizedErrorExtensionProperties.contains(
                node.originalName,
              )) {
                node.isIncluded = false;
                return;
              }
              // Extension on SKError redeclares `errorDomain` and emits
              // duplicate `errorCode` properties:
              // https://github.com/dart-lang/native/issues/3921
              if (ext.extendedType.originalName == 'SKError' &&
                  (node.originalName == 'errorDomain' ||
                      node.originalName == 'errorCode')) {
                node.isIncluded = false;
                return;
              }
            }

            final owner = enclosingCompound(node.parent);
            if (owner != null &&
                (excludedProperties[qualifiedName(owner)]?.contains(
                      node.originalName,
                    ) ??
                    false)) {
              node.isIncluded = false;
            }
          },
          method: (node) {
            final owner = enclosingCompound(node.parent);
            if (owner != null &&
                (excludedMethods[qualifiedName(owner)]?.contains(
                      node.originalName,
                    ) ??
                    false)) {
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
          initializer: (node) {
            if (isImplicitStructInitializer(node)) {
              node.isIncluded = false;
            }
          },
        ),
      ],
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
