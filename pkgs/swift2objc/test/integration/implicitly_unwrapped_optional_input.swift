import Foundation

public var globalIUO: MyClass!

public func funcIUOArg(a: MyClass!) {}
public func funcMultipleIUOArgs(a: MyClass!, b: Int!, c: MyStruct!) {}
public func funcIUOClassReturn() -> MyClass! { return nil }
public func funcIUOIntReturn() -> Int! { return nil }

public class MyClass {
  public var iuoProperty: MyClass!
  public var iuoIntProperty: Int!

  public init(a: MyClass!) {
    self.iuoProperty = a
  }

  public init!(failable: Int) {
    return nil
  }

  public func methodIUOArg(a: MyClass!) {}
  public func methodMultipleIUOArgs(a: MyClass!, b: Int!, c: MyStruct!) {}
  public func methodIUOClassReturn() -> MyClass! { return nil }
  public func methodIUOIntReturn() -> Int! { return nil }
}

public struct MyStruct {
  public var iuoProperty: MyClass!
  public var iuoIntProperty: Int!

  public init(a: MyClass!) {
    self.iuoProperty = a
  }

  public func methodIUOArg(a: MyClass!) {}
}
