import Foundation

public class TestClass {
  private let defaultOther: TestOtherClass
  public weak var weakProperty: TestOtherClass?
  public unowned var unownedProperty: TestOtherClass

  init() {
    let other = TestOtherClass()
    other.value = 42
    self.defaultOther = other
    self.unownedProperty = other
  }

  public func myMethod() -> TestOtherClass {
    return TestOtherClass()
  }

  public static func create() -> TestClass {
    return TestClass()
  }
}

public class TestOtherClass {
  public var value: Int

  public init() {
    self.value = 0
  }

  public func times10(x: Int) -> Int {
    return x * 10
  }
}
