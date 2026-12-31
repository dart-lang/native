public class MyClass {
    public func originalFunc() -> Int {
        return 0
    }
}

public extension MyClass {
    func extensionFunc(p: String) -> Int {
        return 0
    }

    var extensionComputedProp: Int {
        return 0
    }
}

// Multiple extensions on same type
public extension MyClass {
    static func staticExtensionFunc() -> Int {
        return 0
    }
}

public class BareClass {}

public extension BareClass {
    func fromExtension() -> Int {
        return 0
    }
}

// Extension on struct
public struct MyStruct {
    public func originalStructFunc() -> Int {
        return 0
    }
}

public extension MyStruct {
    func extensionStructFunc(p: String) -> Int {
        return 0
    }

    static func extensionStaticFunc() -> Int {
        return 0
    }

    init(value: Int) {}
}

// Extension on enum
public enum MyEnum {
    case myCase
}

public extension MyEnum {
    func extensionEnumFunc() -> Int {
        return 0
    }
}

// Extension on a nested class
public class OuterClass {
    public class InnerClass {
        public func originalNestedFunc() -> Int {
            return 0
        }
    }
}

public extension OuterClass.InnerClass {
    func nestedExtensionFunc() -> Int {
        return 0
    }
}

// Extension on caseless namespace enum
public enum CaselessNamespace {
    public static let baseValue: Int = 1
}

public extension CaselessNamespace {
    static var extensionStaticProp: Int {
        return 2
    }

    static func extensionStaticFunc() -> Int {
        return 3
    }

    init?(unused: Int) {
        return nil
    }

    var extensionInstanceProp: Int {
        return 4
    }

    func extensionInstanceFunc() -> Int {
        return 5
    }
}

// Extension on separate caseless enum with only instance members (should be omitted)
public enum CaselessInstanceOnlyNamespace {}

public extension CaselessInstanceOnlyNamespace {
    func onlyInstanceExtensionFunc() -> Int {
        return 6
    }
}
