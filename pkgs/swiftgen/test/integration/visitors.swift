import Foundation

public struct GenericBox<T> {
  public let item: T
  public init(item: T) {
    self.item = item
  }
}

public class FilteredCounter {
  public var value: Int
  public var secret: Int = 999

  public init(initial: Int) {
    self.value = initial
  }

  public func add(delta: Int) -> Int {
    self.value += delta
    return self.value
  }

  public func genericUnsupported() -> GenericBox<Int> {
    return GenericBox(item: self.value)
  }

  public func makeTarget() -> StubbedTarget {
    return StubbedTarget(seed: self.value)
  }
}

public struct Point {
  public var x: Int
  public var y: Int

  public init(x: Int, y: Int) {
    self.x = x
    self.y = y
  }

  public func sum() -> Int {
    return x + y
  }
}

public enum Status {
  case ok
  case code(Int)
  case hidden

  public func codeValue() -> Int {
    switch self {
    case .ok:
      return 0
    case .code(let c):
      return c
    case .hidden:
      return -1
    }
  }
}

public class StubbedTarget {
  public let seed: Int

  public init(seed: Int) {
    self.seed = seed
  }

  public func hiddenMethod() -> Int {
    return seed * 100
  }
}

public extension StubbedTarget {
  func extraValue() -> Int {
    return seed + 77
  }
}

public class NoExtTarget {
  public init() {}

  public func directValue() -> Int {
    return 12
  }
}

public extension NoExtTarget {
  func omittedExtMethod() -> Int {
    return 99
  }
}

private var _globalCounter: Int = 10
public var globalCounter: Int {
  get { _globalCounter }
  set { _globalCounter = newValue }
}

public func doubleIt(n: Int) -> Int {
  return n * 2
}
