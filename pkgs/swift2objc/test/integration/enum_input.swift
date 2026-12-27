// Basic enum.
public enum CompassPoint {
    case north
    case south
    case east
    case west
}

// Raw value enums, int based.
public enum DayOfWeek: Int {
    case monday = 1, tuesday, wednesday, thursday, friday, saturday, sunday
}

public enum MathConstants: Float {
    case sqrt2 = 1.41421
    case pi = 3.14159
    case e = 2.71828
    case phi = 1.61803
    case gamma = 0.57721
}

public enum Status: String {
    case success = "OK"
    case failure = "ERROR"
}

// Enum with associated values.
public enum Barcode {
    case upc(numberSystem: Int, manufacturer: Int, product: Int, check: Int)
    case qrCode(String)
}

// Indirect (recursive) enums.
// TODO(swift2objc): indirect recursive enums are not supported yet.
public indirect enum ArithmeticExpression {
    case number(Int)
    case addition(ArithmeticExpression, ArithmeticExpression)
    case multiplication(ArithmeticExpression, ArithmeticExpression)
}

// CaseIterable enums.
public enum Beverage: CaseIterable {
    case coffee, tea, juice
}

// Enum with methods and properties.
public enum TrafficLight {
    case red, yellow, green

    public init?(colorName: String) {
        switch colorName.lowercased() {
            case "red": self = .red
            case "yellow": self = .yellow
            case "green": self = .green
            default: return nil
        }
    }

    public var instruction: String {
        switch self {
            case .red: return "Stop"
            case .yellow: return "Prepare to stop"
            case .green: return "Proceed"
        }
    }

    public mutating func advance() {
        switch self {
            case .red: self = .green
            case .green: self = .yellow
            case .yellow: self = .red
        }
    }
}

// Caseless namespace enum.
public enum Namespace {
    public static let constantValue: Int = 42
    public static var mutableValue: Int = 0

    public static func greet(name: String) -> String {
        return "Hello, \(name)"
    }

    public class NestedClass {
        public init() {}
        public func ping() -> Int { return 1 }
    }

    public struct NestedStruct {
        public var value: Int
        public init(value: Int) { self.value = value }
    }

    public enum NestedEnum {
        case first, second
    }

    // Instance members on a caseless enum cannot be called and must be omitted.
    public init?() {
        return nil
    }

    public var instanceProp: Int {
        return 0
    }

    public func instanceFunc() -> Int {
        return 0
    }
}

// Empty caseless namespace enum.
public enum EmptyNamespace {}

// Members and globals referencing a caseless enum must be skipped cleanly.
public typealias NamespaceAlias = Namespace

public class NamespaceConsumer {
    public init() {}
    public init(ns: Namespace?) {}
    public var optNamespace: Namespace? = nil
    public var arrayNamespace: Array<Namespace> = []
    public func takeNamespace(_ x: Namespace) {}
    public func takeOptional(_ x: Namespace?) -> Namespace? { return x }
    public func takeInout(_ x: inout Namespace?) {}
    public func returnTuple() -> (Int, Namespace?) { return (0, nil) }
    public func takeAlias(_ x: NamespaceAlias) {}
    public func takeArray(_ x: Array<Namespace>) {}
    public func ping() -> Int { return 1 }
}

public var globalOptNamespace: Namespace? = nil
public func globalTakeNamespace(_ x: Namespace?) -> Namespace? { return x }
