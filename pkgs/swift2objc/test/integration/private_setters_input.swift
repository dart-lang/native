import Foundation

public class MyClass {
    public var publicSetterProperty: Int

    public private(set) var privateSetterProperty: Int
    public fileprivate(set) var fileprivateSetterProperty: Int
    public internal(set) var internalSetterProperty: Int

    public private(set) var customPrivateSetterProperty: MyOtherClass

    public static var publicSetterStaticProperty: Int = 1
    public private(set) static var privateSetterStaticProperty: Int = 1

    public init(value: Int, other: MyOtherClass) {
        self.publicSetterProperty = value
        self.privateSetterProperty = value
        self.fileprivateSetterProperty = value
        self.internalSetterProperty = value
        self.customPrivateSetterProperty = other
    }
}

public struct MyStruct {
    public var publicSetterProperty: Int

    public private(set) var privateSetterProperty: Int
    public internal(set) var internalSetterProperty: Int

    public private(set) static var privateSetterStaticProperty: Int = 1

    public init(value: Int) {
        self.publicSetterProperty = value
        self.privateSetterProperty = value
        self.internalSetterProperty = value
    }
}

public class MyOtherClass {}
