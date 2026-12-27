// Test preamble text

import Foundation

@objc public class GlobalsWrapper: NSObject {
  @objc static public var defaultWrapper: Int {
    get {
      `default`
    }
  }

  @objc static public func guardWrapper(_ `in`: Int) -> Int {
    return `guard`(`in`)
  }

}

@objc public class SKProductDiscountWrapper: NSObject {
  var wrappedInstance: SKProductDiscount

  init(_ wrappedInstance: SKProductDiscount) {
    self.wrappedInstance = wrappedInstance
  }

  @objc public class TypeWrapper: NSObject {
    private typealias _Wrapped = SKProductDiscount.`Type`

    var wrappedInstance: SKProductDiscount.`Type`

    @objc static public var staticProperty: Int {
      get {
        _Wrapped.staticProperty
      }
    }

    @objc static public var plain: SKProductDiscountWrapper.TypeWrapper {
      get {
        TypeWrapper(_Wrapped.plain)
      }
    }

    init(_ wrappedInstance: SKProductDiscount.`Type`) {
      self.wrappedInstance = wrappedInstance
    }

    @objc public init?(value: Int) {
      if let instance = _Wrapped(value: value) {
        wrappedInstance = instance
      } else {
        return nil
      }
    }

    @objc static public func staticMethod(_ `in`: Int) -> Int {
      return _Wrapped.staticMethod(`in`)
    }

    @objc static public func value(_ arg0: Int) -> SKProductDiscountWrapper.TypeWrapper {
      let result = _Wrapped.value(arg0)
      return TypeWrapper(result)
    }

  }

}

@objc public class repeatWrapper: NSObject {
  private typealias _Wrapped = `repeat`

  var wrappedInstance: `repeat`

  @objc static public var `fileprivate`: Int {
    get {
      _Wrapped.`fileprivate`
    }
  }

  @objc public var `defer`: Int {
    get {
      wrappedInstance.`defer`
    }
  }

  init(_ wrappedInstance: `repeat`) {
    self.wrappedInstance = wrappedInstance
  }

  @objc override public init() {
    wrappedInstance = _Wrapped()
  }

  @objc static public func `fallthrough`() -> Int {
    return _Wrapped.`fallthrough`()
  }

  @objc public func `where`(_ `in`: Int) -> Int {
    return wrappedInstance.`where`(`in`)
  }

  @objc static public func makeTuple() -> Tuple_repeat_Int_where_String {
    let result = _Wrapped.makeTuple()
    return Tuple_repeat_Int_where_String(result)
  }

}

@objc public class structWrapper: NSObject {
  private typealias _Wrapped = `struct`

  var wrappedInstance: `struct`

  @objc public var value: Int {
    get {
      wrappedInstance.value
    }
    set {
      wrappedInstance.value = newValue
    }
  }

  init(_ wrappedInstance: `struct`) {
    self.wrappedInstance = wrappedInstance
  }

  @objc public init(value: Int) {
    wrappedInstance = _Wrapped(value: value)
  }

}

@objc public class switchWrapper: NSObject {
  private typealias _Wrapped = `switch`

  var wrappedInstance: `switch`

  @objc static public var on: switchWrapper {
    get {
      switchWrapper(_Wrapped.on)
    }
  }

  @objc static public var off: switchWrapper {
    get {
      switchWrapper(_Wrapped.off)
    }
  }

  init(_ wrappedInstance: `switch`) {
    self.wrappedInstance = wrappedInstance
  }

  @objc static public func toggle(_ value: switchWrapper) -> switchWrapper {
    let result = _Wrapped.toggle(value.wrappedInstance)
    return switchWrapper(result)
  }

}

@objc public class Tuple_repeat_Int_where_String: NSObject {
  var wrappedInstance: (`repeat`: Int, `where`: String)

  @objc public var `repeat`: Int {
    get {
      wrappedInstance.`repeat`
    }
    set {
      wrappedInstance.`repeat` = newValue
    }
  }

  @objc public var `where`: String {
    get {
      wrappedInstance.`where`
    }
    set {
      wrappedInstance.`where` = newValue
    }
  }

  init(_ wrappedInstance: (`repeat`: Int, `where`: String)) {
    self.wrappedInstance = wrappedInstance
  }

}

