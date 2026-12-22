// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import Foundation

public class SKProductDiscount {
    public enum `Type` {
        case plain
        case value(Int)

        public static var staticProperty: Int {
            return 1
        }

        public static func staticMethod(_ `in`: Int) -> Int {
            return `in`
        }

        public init?(value: Int) {
            if value == 0 {
                return nil
            }
            self = .value(value)
        }
    }
}

public class `repeat` {
    public init() {}

    public var `defer`: Int {
        return 1
    }

    public func `where`(_ `in`: Int) -> Int {
        return `in`
    }

    public static var `fileprivate`: Int {
        return 2
    }

    public static func `fallthrough`() -> Int {
        return 3
    }

    public static func makeTuple() -> (`repeat`: Int, `where`: String) {
        return (`repeat`: 1, `where`: "one")
    }
}

public struct `struct` {
    public var value: Int

    public init(value: Int) {
        self.value = value
    }
}

public enum `switch` {
    case on
    case off

    public static func toggle(_ value: `switch`) -> `switch` {
        switch value {
        case .on:
            return .off
        case .off:
            return .on
        }
    }
}

public var `default`: Int = 1

public func `guard`(_ `in`: Int) -> Int {
    return `in` + `default`
}
