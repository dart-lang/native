// Test preamble text

import Foundation

@objc public class MyOtherClassWrapper: NSObject {
  var wrappedInstance: MyOtherClass

  init(_ wrappedInstance: MyOtherClass) {
    self.wrappedInstance = wrappedInstance
  }

}

@objc public class MyClassWrapper: NSObject {
  var wrappedInstance: MyClass

  @objc public var privateSetterProperty: Int {
    get {
      wrappedInstance.privateSetterProperty
    }
  }

  @objc static public var privateSetterStaticProperty: Int {
    get {
      MyClass.privateSetterStaticProperty
    }
  }

  @objc public var publicSetterProperty: Int {
    get {
      wrappedInstance.publicSetterProperty
    }
    set {
      wrappedInstance.publicSetterProperty = newValue
    }
  }

  @objc public var internalSetterProperty: Int {
    get {
      wrappedInstance.internalSetterProperty
    }
  }

  @objc public var fileprivateSetterProperty: Int {
    get {
      wrappedInstance.fileprivateSetterProperty
    }
  }

  @objc static public var publicSetterStaticProperty: Int {
    get {
      MyClass.publicSetterStaticProperty
    }
    set {
      MyClass.publicSetterStaticProperty = newValue
    }
  }

  @objc public var customPrivateSetterProperty: MyOtherClassWrapper {
    get {
      MyOtherClassWrapper(wrappedInstance.customPrivateSetterProperty)
    }
  }

  init(_ wrappedInstance: MyClass) {
    self.wrappedInstance = wrappedInstance
  }

  @objc public init(value: Int, other: MyOtherClassWrapper) {
    wrappedInstance = MyClass(value: value, other: other.wrappedInstance)
  }

}

@objc public class MyStructWrapper: NSObject {
  var wrappedInstance: MyStruct

  @objc public var privateSetterProperty: Int {
    get {
      wrappedInstance.privateSetterProperty
    }
  }

  @objc static public var privateSetterStaticProperty: Int {
    get {
      MyStruct.privateSetterStaticProperty
    }
  }

  @objc public var publicSetterProperty: Int {
    get {
      wrappedInstance.publicSetterProperty
    }
    set {
      wrappedInstance.publicSetterProperty = newValue
    }
  }

  @objc public var internalSetterProperty: Int {
    get {
      wrappedInstance.internalSetterProperty
    }
  }

  init(_ wrappedInstance: MyStruct) {
    self.wrappedInstance = wrappedInstance
  }

  @objc public init(value: Int) {
    wrappedInstance = MyStruct(value: value)
  }

}

