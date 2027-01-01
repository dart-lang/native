// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

API_AVAILABLE(macos(12.0), ios(15.0))
@interface AvailInterface : NSObject
@end

API_AVAILABLE(macos(14.0), ios(17.0))
@interface NewerInterface : NSObject
@end

API_AVAILABLE(macos(13.0))
@protocol AvailProtocol <NSObject>
- (void)handleInterface:(NewerInterface*)arg API_AVAILABLE(macos(14.0), ios(17.0));
@end

struct AvailStruct {
  int x;
} API_AVAILABLE(macos(12.1));

struct API_AVAILABLE(macos(12.1)) AvailNestedStruct {
  struct AvailStruct* inner;
};

struct API_AVAILABLE(macos(12.1)) AvailRecursiveStruct {
  struct AvailRecursiveStruct* next;
  struct AvailStruct* value;
};

union AvailUnion {
  int a;
  double b;
} API_AVAILABLE(macos(12.2));

typedef NS_ENUM(NSInteger, AvailEnum) {
  AvailEnumZero = 0,
} API_AVAILABLE(macos(12.3));

typedef struct AvailStruct AvailTypealias API_AVAILABLE(macos(12.1));

typedef void (*AvailFnPtr)(AvailEnum) API_AVAILABLE(macos(12.3));

struct IosUnavailStruct {
  int x;
} API_UNAVAILABLE(ios);

struct DeprecatedStruct {
  int x;
} API_DEPRECATED("old", macos(10.15, 13.0));

struct AlwaysDeprecatedStruct {
  int x;
} __attribute__((deprecated));

typedef void (^InterfaceBlock)(AvailInterface* arg)
    API_AVAILABLE(macos(12.0), ios(15.0));
typedef void (^NullableInterfaceBlock)(AvailInterface* _Nullable arg)
    API_AVAILABLE(macos(12.0), ios(15.0));
typedef void (^ProtocolParamBlock)(id<AvailProtocol> arg)
    API_AVAILABLE(macos(13.0));
typedef void (^StructBlock)(struct AvailStruct arg)
    API_AVAILABLE(macos(12.1));
typedef void (^NestedStructBlock)(struct AvailNestedStruct arg)
    API_AVAILABLE(macos(12.1));
typedef void (^RecursiveStructBlock)(struct AvailRecursiveStruct arg)
    API_AVAILABLE(macos(12.1));
typedef void (^UnionBlock)(union AvailUnion arg)
    API_AVAILABLE(macos(12.2));
typedef void (^EnumBlock)(AvailEnum arg)
    API_AVAILABLE(macos(12.3));
typedef void (^PointerBlock)(struct AvailStruct* arg)
    API_AVAILABLE(macos(12.1));
typedef void (^TypealiasBlock)(AvailTypealias arg)
    API_AVAILABLE(macos(12.1));
typedef void (^FuncPtrBlock)(AvailFnPtr arg)
    API_AVAILABLE(macos(12.3));
typedef void (^NestedBlockBlock)(InterfaceBlock arg)
    API_AVAILABLE(macos(12.0), ios(15.0));
typedef void (^MixedAvailabilityBlock)(
    AvailInterface* a, NewerInterface* b, struct IosUnavailStruct c)
    API_AVAILABLE(macos(14.0)) API_UNAVAILABLE(ios);
typedef void (^DeprecatedBlock)(struct DeprecatedStruct arg)
    API_DEPRECATED("old", macos(10.15, 13.0));
typedef void (^AlwaysDeprecatedBlock)(struct AlwaysDeprecatedStruct arg)
    __attribute__((deprecated));
typedef void (^AlwaysAvailableBlock)(int arg);
typedef void (^DeprecatedAndNewerBlock)(
    struct AlwaysDeprecatedStruct a, NewerInterface* b)
    API_AVAILABLE(macos(14.0), ios(17.0)) __attribute__((deprecated));

NS_ASSUME_NONNULL_END
