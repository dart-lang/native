// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:swiftgen/src/generator.dart';
import 'package:test/test.dart';

void main() {
  test(
    'parseSwiftModuleObjCHeader extracts only module-scoped Swift decls',
    () {
      const header = '''
# define SWIFT_CLASS(SWIFT_NAME) SWIFT_RUNTIME_NAME(SWIFT_NAME)
# define SWIFT_CLASS_NAMED(SWIFT_NAME) SWIFT_COMPILE_NAME(SWIFT_NAME)
# define SWIFT_PROTOCOL(SWIFT_NAME) SWIFT_RUNTIME_NAME(SWIFT_NAME)
# define SWIFT_PROTOCOL_NAMED(SWIFT_NAME) SWIFT_COMPILE_NAME(SWIFT_NAME)

@import Foundation;
@import UIKit;

@class ForwardClass;
@protocol ForwardProto;

SWIFT_CLASS("_TtC6MyMod10PlainClass")
@interface PlainClass : NSObject
@end

SWIFT_RESILIENT_CLASS("_TtC6MyMod14ResilientClass")
@interface ResilientClass : NSObject
@end

SWIFT_CLASS("_TtC6MyMod10AvailClass") SWIFT_AVAILABILITY(macos,introduced=12.0)
@interface AvailClass : NSObject
@end

SWIFT_CLASS_NAMED("ExplicitClass")
@interface CustomObjCClass : NSObject
@end

SWIFT_RESILIENT_CLASS_NAMED("ExplicitResilientClass")
@interface CustomResilientClass : NSObject
@end

SWIFT_CLASS("CustomRuntimeClass")
@interface CustomRuntimeClass : NSObject
@end

SWIFT_RESILIENT_CLASS("CustomResilientRuntimeClass")
@interface CustomResilientRuntimeClass : NSObject
@end

SWIFT_CLASS("_TtC6MyMod3Sub")
@interface Sub : PlainClass <PlainProto>
@end

SWIFT_PROTOCOL("_TtP6MyMod10PlainProto_")
@protocol PlainProto
@end

SWIFT_PROTOCOL("_TtP6MyMod10AvailProto_") SWIFT_AVAILABILITY(macos,introduced=12.0)
@protocol AvailProto
@end

SWIFT_PROTOCOL_NAMED("ExplicitProto")
@protocol CustomObjCProto
@end

SWIFT_PROTOCOL("CustomRuntimeProto")
@protocol CustomRuntimeProto
@end

@interface PlainClass (SWIFT_EXTENSION(MyMod))
- (void)extMethod;
@end

@interface UIView (SWIFT_EXTENSION(MyMod))
- (void)viewExt;
@end
''';

      final parsed = parseSwiftModuleObjCHeader(header);
      expect(parsed.interfaces, {
        'PlainClass',
        'ResilientClass',
        'AvailClass',
        'Sub',
      });
      expect(parsed.protocols, {'PlainProto', 'AvailProto'});
    },
  );
}
