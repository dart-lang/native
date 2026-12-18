import Foundation

public class CustomIndex {}

public class ClassWithSubscripts {
    public subscript(index: Int) -> String {
        get { "" }
        set {}
    }

    public subscript(x: Int, y: Int) -> String {
        get { "" }
        set {}
    }

    public subscript() -> String {
        get { "" }
        set {}
    }

    public static subscript(index: Int) -> String {
        get { "" }
        set {}
    }

    public subscript(index: CustomIndex) -> String {
        get { "" }
        set {}
    }

    public subscript(index: Int?) -> String {
        get { "" }
        set {}
    }

    public subscript(throwing index: Int) -> String {
        get throws { "" }
    }

    public subscript(async index: Int) -> String {
        get async { "" }
    }

    public subscript(at index: Int) -> String {
        get { "" }
        set {}
    }

    public subscript(key: String) -> Int {
        get { 0 }
        set {}
    }

    public subscript(custom key: String) -> CustomIndex {
        get { CustomIndex() }
    }

    public subscript(readOnly index: Int) -> Int {
        get { 0 }
    }
}

public class ClassWithGetValue {
    public func getValue() -> Int { 0 }

    public subscript(index: Int) -> Int {
        get { 0 }
        set {}
    }

    public subscript(newValue: Int, other: Int) -> Int {
        get { 0 }
        set {}
    }
}

public struct StructWithSubscript {
    public subscript(index: Int) -> String {
        get { "" }
        set {}
    }
}

public enum EnumWithSubscript {
    case only

    public subscript(index: Int) -> Int {
        get { 0 }
    }
}

public extension StructWithSubscript {
    subscript(extra index: Int) -> Int {
        get { 0 }
    }
}
