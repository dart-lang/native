// Test preamble text

import Foundation

@objc public class GlobalsWrapper: NSObject {
  @objc static public func regularAddWrapper(_ a: Int, _ b: Int) -> Int {
    return regularAdd(a, b)
  }

}

@objc public class VariadicExampleWrapper: NSObject {
  var wrappedInstance: VariadicExample

  init(_ wrappedInstance: VariadicExample) {
    self.wrappedInstance = wrappedInstance
  }

  @objc override public init() {
    wrappedInstance = VariadicExample()
  }

  @objc public func identity(_ x: Int) -> Int {
    return wrappedInstance.identity(x)
  }

}

