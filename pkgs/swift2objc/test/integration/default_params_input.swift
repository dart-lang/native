import Foundation

public enum Mode { case fast, slow }

public class MyClass {
    public init(value: Int = 1, _ label: String = "a, b)") {}

    public func namedDefault(a: Int, b: Int = 12) -> Int { a + b }
    public func allDefaults(a: Int = 1, b: Int = 2, c: Int = 3) -> Int { a + b + c }
    public func middleDefault(a: Int = 1, b: Int) -> Int { a + b }
    public func unnamedDefaults(_ a: Int, _ b: Int = 2, _ c: Int = 3) -> Int { a + b + c }
    public func unnamedMiddleDefault(_ a: Int = 1, _ b: Int) -> Int { a + b }
    public func mixedDefault(_ a: Int = 1, b: Int) -> Int { a + b }

    public func expressionDefaults(
        n: Int = max(1, 2),
        s: String = "x, (y)",
        m: Mode = .fast,
        o: MyOtherClass = MyOtherClass(),
        opt: MyOtherClass? = nil
    ) {}

    public func literalDefault(file: String = #file, line: Int = #line) {}

    public func throwingDefault(a: Int = 1) throws -> Int { a }
    public func asyncDefault(a: Int = 1) async -> Int { a }

    public static func staticDefault(a: Int = 1) -> Int { a }
}

public struct MyStruct {
    public init(value: Int = 1) {}
    public func structDefault(a: Int = 1) -> Int { a }
}

public class MyOtherClass {
    public init() {}
}

public func globalDefault(a: Int, b: Int = 5) -> Int { a + b }
