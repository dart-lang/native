// Test preamble text

import Foundation

@objc public class OuterClassWrapper: NSObject {
  var wrappedInstance: OuterClass

  init(_ wrappedInstance: OuterClass) {
    self.wrappedInstance = wrappedInstance
  }

  @objc static public func makeOuter() -> OuterClassWrapper {
    let result = OuterClass.makeOuter()
    return OuterClassWrapper(result)
  }

  @objc static public func makeInnerClass() -> OuterClassWrapper.InnerClassWrapper {
    let result = OuterClass.makeInnerClass()
    return OuterClassWrapper.InnerClassWrapper(result)
  }

  @objc public func makeInnermost() -> OuterClassWrapper.InnerClassWrapper.InnermostClassWrapper {
    let result = wrappedInstance.makeInnermost()
    return OuterClassWrapper.InnerClassWrapper.InnermostClassWrapper(result)
  }

  @objc static public func makeInnerStruct() -> OuterClassWrapper.InnerStructWrapper {
    let result = OuterClass.makeInnerStruct()
    return OuterClassWrapper.InnerStructWrapper(result)
  }

  @objc public func makeOther() -> OuterStructWrapper.InnerClassWrapper {
    let result = wrappedInstance.makeOther()
    return OuterStructWrapper.InnerClassWrapper(result)
  }

  @objc public class InnerClassWrapper: NSObject {
    var wrappedInstance: OuterClass.InnerClass

    init(_ wrappedInstance: OuterClass.InnerClass) {
      self.wrappedInstance = wrappedInstance
    }

    @objc static public func makeOuter() -> OuterClassWrapper {
      let result = OuterClass.InnerClass.makeOuter()
      return OuterClassWrapper(result)
    }

    @objc static public func makeInner() -> OuterClassWrapper.InnerClassWrapper {
      let result = OuterClass.InnerClass.makeInner()
      return InnerClassWrapper(result)
    }

    @objc public class InnermostClassWrapper: NSObject {
      var wrappedInstance: OuterClass.InnerClass.InnermostClass

      init(_ wrappedInstance: OuterClass.InnerClass.InnermostClass) {
        self.wrappedInstance = wrappedInstance
      }

      @objc static public func makeInnermost() -> OuterClassWrapper.InnerClassWrapper.InnermostClassWrapper {
        let result = OuterClass.InnerClass.InnermostClass.makeInnermost()
        return InnermostClassWrapper(result)
      }

      @objc public class DeepestClassWrapper: NSObject {
        var wrappedInstance: OuterClass.InnerClass.InnermostClass.DeepestClass

        init(_ wrappedInstance: OuterClass.InnerClass.InnermostClass.DeepestClass) {
          self.wrappedInstance = wrappedInstance
        }

        @objc static public func makeDeepest() -> OuterClassWrapper.InnerClassWrapper.InnermostClassWrapper.DeepestClassWrapper {
          let result = OuterClass.InnerClass.InnermostClass.DeepestClass.makeDeepest()
          return DeepestClassWrapper(result)
        }

      }

    }

  }

  @objc public class InnerStructWrapper: NSObject {
    var wrappedInstance: OuterClass.InnerStruct

    init(_ wrappedInstance: OuterClass.InnerStruct) {
      self.wrappedInstance = wrappedInstance
    }

    @objc static public func makeOuter() -> OuterClassWrapper {
      let result = OuterClass.InnerStruct.makeOuter()
      return OuterClassWrapper(result)
    }

    @objc static public func makeInner() -> OuterClassWrapper.InnerStructWrapper {
      let result = OuterClass.InnerStruct.makeInner()
      return InnerStructWrapper(result)
    }

  }

}

@objc public class OuterStructWrapper: NSObject {
  var wrappedInstance: OuterStruct

  init(_ wrappedInstance: OuterStruct) {
    self.wrappedInstance = wrappedInstance
  }

  @objc static public func makeOuter() -> OuterStructWrapper {
    let result = OuterStruct.makeOuter()
    return OuterStructWrapper(result)
  }

  @objc static public func makeInnerStruct() -> OuterStructWrapper.InnerStructWrapper {
    let result = OuterStruct.makeInnerStruct()
    return OuterStructWrapper.InnerStructWrapper(result)
  }

  @objc public func makeDeepest() -> OuterClassWrapper.InnerClassWrapper.InnermostClassWrapper.DeepestClassWrapper {
    let result = wrappedInstance.makeDeepest()
    return OuterClassWrapper.InnerClassWrapper.InnermostClassWrapper.DeepestClassWrapper(result)
  }

  @objc public func makeInnermost() -> OuterClassWrapper.InnerClassWrapper.InnermostClassWrapper {
    let result = wrappedInstance.makeInnermost()
    return OuterClassWrapper.InnerClassWrapper.InnermostClassWrapper(result)
  }

  @objc static public func makeInnerClass() -> OuterStructWrapper.InnerClassWrapper {
    let result = OuterStruct.makeInnerClass()
    return OuterStructWrapper.InnerClassWrapper(result)
  }

  @objc public func makeOther() -> OuterClassWrapper.InnerClassWrapper {
    let result = wrappedInstance.makeOther()
    return OuterClassWrapper.InnerClassWrapper(result)
  }

  @objc public class InnerStructWrapper: NSObject {
    var wrappedInstance: OuterStruct.InnerStruct

    init(_ wrappedInstance: OuterStruct.InnerStruct) {
      self.wrappedInstance = wrappedInstance
    }

    @objc static public func makeOuter() -> OuterStructWrapper {
      let result = OuterStruct.InnerStruct.makeOuter()
      return OuterStructWrapper(result)
    }

    @objc static public func makeInner() -> OuterStructWrapper.InnerStructWrapper {
      let result = OuterStruct.InnerStruct.makeInner()
      return InnerStructWrapper(result)
    }

  }

  @objc public class InnerClassWrapper: NSObject {
    var wrappedInstance: OuterStruct.InnerClass

    init(_ wrappedInstance: OuterStruct.InnerClass) {
      self.wrappedInstance = wrappedInstance
    }

    @objc static public func makeOuter() -> OuterStructWrapper {
      let result = OuterStruct.InnerClass.makeOuter()
      return OuterStructWrapper(result)
    }

    @objc static public func makeInner() -> OuterStructWrapper.InnerClassWrapper {
      let result = OuterStruct.InnerClass.makeInner()
      return InnerClassWrapper(result)
    }

  }

}

