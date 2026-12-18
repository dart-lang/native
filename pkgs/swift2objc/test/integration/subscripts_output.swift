// Test preamble text

import Foundation

@objc public class CustomIndexWrapper: NSObject {
  var wrappedInstance: CustomIndex

  init(_ wrappedInstance: CustomIndex) {
    self.wrappedInstance = wrappedInstance
  }

}

@objc public class ClassWithSubscriptsWrapper: NSObject {
  var wrappedInstance: ClassWithSubscripts

  init(_ wrappedInstance: ClassWithSubscripts) {
    self.wrappedInstance = wrappedInstance
  }

  @objc public func getValue(_ index: Int) -> String {
    return wrappedInstance[index]
  }

  @objc public func setValue(_ index: Int, newValue: String) {
    wrappedInstance[index] = newValue
  }

  @objc public func getValue1(_ x: Int, _ y: Int) -> String {
    return wrappedInstance[x, y]
  }

  @objc public func setValue1(_ x: Int, _ y: Int, newValue: String) {
    wrappedInstance[x, y] = newValue
  }

  @objc public func getValue2() -> String {
    return wrappedInstance[]
  }

  @objc public func setValue2(newValue: String) {
    wrappedInstance[] = newValue
  }

  @objc static public func getValue3(_ index: Int) -> String {
    return ClassWithSubscripts[index]
  }

  @objc static public func setValue3(_ index: Int, newValue: String) {
    ClassWithSubscripts[index] = newValue
  }

  @objc public func getValue4(_ index: CustomIndexWrapper) -> String {
    return wrappedInstance[index.wrappedInstance]
  }

  @objc public func setValue4(_ index: CustomIndexWrapper, newValue: String) {
    wrappedInstance[index.wrappedInstance] = newValue
  }

  @objc public func getValue5(_ index: IntWrapper?) -> String {
    return wrappedInstance[index?.wrappedInstance]
  }

  @objc public func setValue5(_ index: IntWrapper?, newValue: String) {
    wrappedInstance[index?.wrappedInstance] = newValue
  }

  @objc public func getValue6(throwing index: Int) throws -> String {
    return try wrappedInstance[throwing: index]
  }

  @objc public func getValue7(async index: Int) async -> String {
    return await wrappedInstance[async: index]
  }

  @objc public func getValue8(at index: Int) -> String {
    return wrappedInstance[at: index]
  }

  @objc public func setValue8(at index: Int, newValue: String) {
    wrappedInstance[at: index] = newValue
  }

  @objc public func getValue9(_ key: String) -> Int {
    return wrappedInstance[key]
  }

  @objc public func setValue9(_ key: String, newValue: Int) {
    wrappedInstance[key] = newValue
  }

  @objc public func getValue10(custom key: String) -> CustomIndexWrapper {
    let result = wrappedInstance[custom: key]
    return CustomIndexWrapper(result)
  }

  @objc public func getValue11(readOnly index: Int) -> Int {
    return wrappedInstance[readOnly: index]
  }

}

@objc public class ClassWithGetValueWrapper: NSObject {
  var wrappedInstance: ClassWithGetValue

  init(_ wrappedInstance: ClassWithGetValue) {
    self.wrappedInstance = wrappedInstance
  }

  @objc public func getValue() -> Int {
    return wrappedInstance.getValue()
  }

  @objc public func getValue1(_ index: Int) -> Int {
    return wrappedInstance[index]
  }

  @objc public func setValue1(_ index: Int, newValue: Int) {
    wrappedInstance[index] = newValue
  }

  @objc public func getValue2(_ newValue: Int, _ other: Int) -> Int {
    return wrappedInstance[newValue, other]
  }

  @objc public func setValue2(_ newValue: Int, _ other: Int, newValue newValue1: Int) {
    wrappedInstance[newValue, other] = newValue1
  }

}

@objc public class StructWithSubscriptWrapper: NSObject {
  var wrappedInstance: StructWithSubscript

  init(_ wrappedInstance: StructWithSubscript) {
    self.wrappedInstance = wrappedInstance
  }

  @objc public func getValue(_ index: Int) -> String {
    return wrappedInstance[index]
  }

  @objc public func setValue(_ index: Int, newValue: String) {
    wrappedInstance[index] = newValue
  }

}

@objc public class EnumWithSubscriptWrapper: NSObject {
  var wrappedInstance: EnumWithSubscript

  @objc static public var only: EnumWithSubscriptWrapper {
    get {
      EnumWithSubscriptWrapper(EnumWithSubscript.only)
    }
  }

  init(_ wrappedInstance: EnumWithSubscript) {
    self.wrappedInstance = wrappedInstance
  }

  @objc public func getValue(_ index: Int) -> Int {
    return wrappedInstance[index]
  }

}

@objc public class IntWrapper: NSObject {
  @objc public var wrappedInstance: Int

  @objc public init(_ wrappedInstance: Int) {
    self.wrappedInstance = wrappedInstance
  }

}

@objc extension StructWithSubscriptWrapper {
  @objc public func getValue1(extra index: Int) -> Int {
    return wrappedInstance[extra: index]
  }

}
