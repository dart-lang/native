// Test preamble text

import Foundation

@objc public class GlobalsWrapper: NSObject {
  @objc static public var globalIUOWrapper: MyClassWrapper? {
    get {
      globalIUO == nil ? nil : MyClassWrapper(globalIUO!)
    }
  }

  @objc static public func funcIUOArgWrapper(a: MyClassWrapper?) {
    return funcIUOArg(a: a?.wrappedInstance)
  }

  @objc static public func funcIUOIntReturnWrapper() -> IntWrapper? {
    let result = funcIUOIntReturn()
    return result == nil ? nil : IntWrapper(result!)
  }

  @objc static public func funcIUOClassReturnWrapper() -> MyClassWrapper? {
    let result = funcIUOClassReturn()
    return result == nil ? nil : MyClassWrapper(result!)
  }

  @objc static public func funcMultipleIUOArgsWrapper(a: MyClassWrapper?, b: IntWrapper?, c: MyStructWrapper?) {
    return funcMultipleIUOArgs(a: a?.wrappedInstance, b: b?.wrappedInstance, c: c?.wrappedInstance)
  }

}

@objc public class MyClassWrapper: NSObject {
  var wrappedInstance: MyClass

  @objc public var iuoProperty: MyClassWrapper? {
    get {
      wrappedInstance.iuoProperty == nil ? nil : MyClassWrapper(wrappedInstance.iuoProperty!)
    }
    set {
      wrappedInstance.iuoProperty = newValue?.wrappedInstance
    }
  }

  @objc public var iuoIntProperty: IntWrapper? {
    get {
      wrappedInstance.iuoIntProperty == nil ? nil : IntWrapper(wrappedInstance.iuoIntProperty!)
    }
    set {
      wrappedInstance.iuoIntProperty = newValue?.wrappedInstance
    }
  }

  init(_ wrappedInstance: MyClass) {
    self.wrappedInstance = wrappedInstance
  }

  @objc public init(a: MyClassWrapper?) {
    wrappedInstance = MyClass(a: a?.wrappedInstance)
  }

  @objc public init?(failable: Int) {
    if let instance = MyClass(failable: failable) {
      wrappedInstance = instance
    } else {
      return nil
    }
  }

  @objc public func methodIUOArg(a: MyClassWrapper?) {
    return wrappedInstance.methodIUOArg(a: a?.wrappedInstance)
  }

  @objc public func methodIUOIntReturn() -> IntWrapper? {
    let result = wrappedInstance.methodIUOIntReturn()
    return result == nil ? nil : IntWrapper(result!)
  }

  @objc public func methodIUOClassReturn() -> MyClassWrapper? {
    let result = wrappedInstance.methodIUOClassReturn()
    return result == nil ? nil : MyClassWrapper(result!)
  }

  @objc public func methodMultipleIUOArgs(a: MyClassWrapper?, b: IntWrapper?, c: MyStructWrapper?) {
    return wrappedInstance.methodMultipleIUOArgs(a: a?.wrappedInstance, b: b?.wrappedInstance, c: c?.wrappedInstance)
  }

}

@objc public class MyStructWrapper: NSObject {
  var wrappedInstance: MyStruct

  @objc public var iuoProperty: MyClassWrapper? {
    get {
      wrappedInstance.iuoProperty == nil ? nil : MyClassWrapper(wrappedInstance.iuoProperty!)
    }
    set {
      wrappedInstance.iuoProperty = newValue?.wrappedInstance
    }
  }

  @objc public var iuoIntProperty: IntWrapper? {
    get {
      wrappedInstance.iuoIntProperty == nil ? nil : IntWrapper(wrappedInstance.iuoIntProperty!)
    }
    set {
      wrappedInstance.iuoIntProperty = newValue?.wrappedInstance
    }
  }

  init(_ wrappedInstance: MyStruct) {
    self.wrappedInstance = wrappedInstance
  }

  @objc public init(a: MyClassWrapper?) {
    wrappedInstance = MyStruct(a: a?.wrappedInstance)
  }

  @objc public func methodIUOArg(a: MyClassWrapper?) {
    return wrappedInstance.methodIUOArg(a: a?.wrappedInstance)
  }

}

@objc public class IntWrapper: NSObject {
  @objc public var wrappedInstance: Int

  @objc public init(_ wrappedInstance: Int) {
    self.wrappedInstance = wrappedInstance
  }

}

