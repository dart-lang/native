public func arithmeticMean(_ numbers: Double...) -> Double {
  return numbers.isEmpty ? 0 : numbers.reduce(0, +) / Double(numbers.count)
}

public func regularAdd(_ a: Int, _ b: Int) -> Int {
  return a + b
}

public class VariadicExample {
  public init() {}

  public init(values: Double...) {}

  public func mean(_ numbers: Double...) -> Double {
    return 0
  }

  public static func staticMean(_ numbers: Double...) -> Double {
    return 0
  }

  public func identity(_ x: Int) -> Int {
    return x
  }
}
