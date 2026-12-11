// Test preamble text

import Foundation

@objc public class GlobalsWrapper: NSObject {
  @objc static public func globalDefaultWrapper(a: Int, b: Int) -> Int {
    return globalDefault(a: a, b: b)
  }

  @objc static public func globalDefaultWrapper(a: Int) -> Int {
    return globalDefault(a: a)
  }

}

@objc public class MyOtherClassWrapper: NSObject {
  var wrappedInstance: MyOtherClass

  init(_ wrappedInstance: MyOtherClass) {
    self.wrappedInstance = wrappedInstance
  }

  @objc override public init() {
    wrappedInstance = MyOtherClass()
  }

}

@objc public class MyClashingClassWrapper: NSObject {
  var wrappedInstance: MyClashingClass

  @objc public var property: Int {
    get {
      wrappedInstance.property
    }
  }

  init(_ wrappedInstance: MyClashingClass) {
    self.wrappedInstance = wrappedInstance
  }

  @objc public init(x: Int) {
    wrappedInstance = MyClashingClass(x: x)
  }

  @objc override public init() {
    wrappedInstance = MyClashingClass()
  }

  @objc public func sameLabels(a: Int, b: Int) {
    return wrappedInstance.sameLabels(a: a, b: b)
  }

  @objc public func sameLabels(a: String) {
    return wrappedInstance.sameLabels(a: a)
  }

  @objc public func sameOverload(a: Int) {
    return wrappedInstance.sameOverload(a: a)
  }

  @objc public func sameOverload(b: Int) {
    return wrappedInstance.sameOverload(b: b)
  }

  @objc public func existing(a: Int) {
    return wrappedInstance.existing(a: a)
  }

  @objc public func existing() {
    return wrappedInstance.existing()
  }

  @objc public func property(a: Int) -> Int {
    return wrappedInstance.property(a: a)
  }

}

@objc public class ModeWrapper: NSObject {
  var wrappedInstance: Mode

  @objc static public var fast: ModeWrapper {
    get {
      ModeWrapper(Mode.fast)
    }
  }

  @objc static public var slow: ModeWrapper {
    get {
      ModeWrapper(Mode.slow)
    }
  }

  init(_ wrappedInstance: Mode) {
    self.wrappedInstance = wrappedInstance
  }

}

@objc public class MyClassWrapper: NSObject {
  var wrappedInstance: MyClass

  init(_ wrappedInstance: MyClass) {
    self.wrappedInstance = wrappedInstance
  }

  @objc public init(value: Int, _ label: String) {
    wrappedInstance = MyClass(value: value, label)
  }

  @objc public init(value: Int) {
    wrappedInstance = MyClass(value: value)
  }

  @objc override public init() {
    wrappedInstance = MyClass()
  }

  @objc public func allDefaults(a: Int, b: Int, c: Int) -> Int {
    return wrappedInstance.allDefaults(a: a, b: b, c: c)
  }

  @objc public func allDefaults(a: Int, b: Int) -> Int {
    return wrappedInstance.allDefaults(a: a, b: b)
  }

  @objc public func allDefaults(a: Int) -> Int {
    return wrappedInstance.allDefaults(a: a)
  }

  @objc public func allDefaults() -> Int {
    return wrappedInstance.allDefaults()
  }

  @objc public func asyncDefault(a: Int) async -> Int {
    return await wrappedInstance.asyncDefault(a: a)
  }

  @objc public func asyncDefault() async -> Int {
    return await wrappedInstance.asyncDefault()
  }

  @objc public func mixedDefault(_ a: Int, b: Int) -> Int {
    return wrappedInstance.mixedDefault(a, b: b)
  }

  @objc public func mixedDefault(b: Int) -> Int {
    return wrappedInstance.mixedDefault(b: b)
  }

  @objc public func namedDefault(a: Int, b: Int) -> Int {
    return wrappedInstance.namedDefault(a: a, b: b)
  }

  @objc public func namedDefault(a: Int) -> Int {
    return wrappedInstance.namedDefault(a: a)
  }

  @objc public func middleDefault(a: Int, b: Int) -> Int {
    return wrappedInstance.middleDefault(a: a, b: b)
  }

  @objc public func middleDefault(b: Int) -> Int {
    return wrappedInstance.middleDefault(b: b)
  }

  @objc static public func staticDefault(a: Int) -> Int {
    return MyClass.staticDefault(a: a)
  }

  @objc static public func staticDefault() -> Int {
    return MyClass.staticDefault()
  }

  @objc public func literalDefault(file: String, line: Int) {
    return wrappedInstance.literalDefault(file: file, line: line)
  }

  @objc public func literalDefault(file: String) {
    return wrappedInstance.literalDefault(file: file)
  }

  @objc public func literalDefault() {
    return wrappedInstance.literalDefault()
  }

  @objc public func throwingDefault(a: Int) throws -> IntWrapper {
    let result = try wrappedInstance.throwingDefault(a: a)
    return IntWrapper(result)
  }

  @objc public func throwingDefault() throws -> IntWrapper {
    let result = try wrappedInstance.throwingDefault()
    return IntWrapper(result)
  }

  @objc public func unnamedDefaults(_ a: Int, _ b: Int, _ c: Int) -> Int {
    return wrappedInstance.unnamedDefaults(a, b, c)
  }

  @objc public func unnamedDefaults(_ a: Int, _ b: Int) -> Int {
    return wrappedInstance.unnamedDefaults(a, b)
  }

  @objc public func unnamedDefaults(_ a: Int) -> Int {
    return wrappedInstance.unnamedDefaults(a)
  }

  @objc public func expressionDefaults(n: Int, s: String, m: ModeWrapper, o: MyOtherClassWrapper, opt: MyOtherClassWrapper?) {
    return wrappedInstance.expressionDefaults(n: n, s: s, m: m.wrappedInstance, o: o.wrappedInstance, opt: opt?.wrappedInstance)
  }

  @objc public func expressionDefaults(n: Int, s: String, m: ModeWrapper, o: MyOtherClassWrapper) {
    return wrappedInstance.expressionDefaults(n: n, s: s, m: m.wrappedInstance, o: o.wrappedInstance)
  }

  @objc public func expressionDefaults(n: Int, s: String, m: ModeWrapper) {
    return wrappedInstance.expressionDefaults(n: n, s: s, m: m.wrappedInstance)
  }

  @objc public func expressionDefaults(n: Int, s: String) {
    return wrappedInstance.expressionDefaults(n: n, s: s)
  }

  @objc public func expressionDefaults(n: Int) {
    return wrappedInstance.expressionDefaults(n: n)
  }

  @objc public func expressionDefaults() {
    return wrappedInstance.expressionDefaults()
  }

  @objc public func unnamedMiddleDefault(_ a: Int, _ b: Int) -> Int {
    return wrappedInstance.unnamedMiddleDefault(a, b)
  }

}

@objc public class MyStructWrapper: NSObject {
  var wrappedInstance: MyStruct

  init(_ wrappedInstance: MyStruct) {
    self.wrappedInstance = wrappedInstance
  }

  @objc public init(value: Int) {
    wrappedInstance = MyStruct(value: value)
  }

  @objc override public init() {
    wrappedInstance = MyStruct()
  }

  @objc public func structDefault(a: Int) -> Int {
    return wrappedInstance.structDefault(a: a)
  }

  @objc public func structDefault() -> Int {
    return wrappedInstance.structDefault()
  }

}

@objc public class IntWrapper: NSObject {
  @objc public var wrappedInstance: Int

  @objc public init(_ wrappedInstance: Int) {
    self.wrappedInstance = wrappedInstance
  }

}

