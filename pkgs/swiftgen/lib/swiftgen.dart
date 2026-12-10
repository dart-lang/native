// Copyright (c) 2025, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

export 'package:swift2objc/swift2objc.dart'
    show
        ApiDumperVisitor,
        AstNode,
        Compound,
        DeclNode,
        EnumCase,
        EnumClass,
        Extension,
        Func,
        Global,
        Initializer,
        Method,
        NamedNode,
        Param,
        Property,
        Struct,
        SwiftClass,
        Visitor;

export 'src/config.dart'
    show
        FfiGeneratorOptions,
        ObjCCompatibleSwiftFileInput,
        Output,
        SwiftFileInput,
        SwiftGenerator,
        SwiftModuleInput,
        SwiftWrapperFile,
        Target;
export 'src/generator.dart' show SwiftGenGenerator;
