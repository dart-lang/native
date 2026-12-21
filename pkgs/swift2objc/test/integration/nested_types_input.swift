public class OuterClass {
  public static func makeOuter() -> OuterClass { return OuterClass(); }
  public static func makeInnerClass() -> InnerClass { return InnerClass(); }
  public static func makeInnerStruct() -> InnerStruct { return InnerStruct(); }

  public class InnerClass {
    public static func makeOuter() -> OuterClass { return OuterClass(); }
    public static func makeInner() -> InnerClass { return InnerClass(); }

    public class InnermostClass {
      public static func makeInnermost() -> InnermostClass {
        return InnermostClass();
      }

      public class DeepestClass {
        public static func makeDeepest() -> DeepestClass {
          return DeepestClass();
        }
      }
    }
  }

  public struct InnerStruct {
    public static func makeOuter() -> OuterClass { return OuterClass(); }
    public static func makeInner() -> InnerStruct { return InnerStruct(); }
  }

  public func makeOther() -> OuterStruct.InnerClass {
    return OuterStruct.InnerClass();
  }

  public func makeInnermost() -> InnerClass.InnermostClass {
    return InnerClass.InnermostClass();
  }
}

public struct OuterStruct {
  public static func makeOuter() -> OuterStruct { return OuterStruct(); }
  public static func makeInnerClass() -> InnerClass { return InnerClass(); }
  public static func makeInnerStruct() -> InnerStruct { return InnerStruct(); }

  public class InnerClass {
    public static func makeOuter() -> OuterStruct { return OuterStruct(); }
    public static func makeInner() -> InnerClass { return InnerClass(); }
  }

  public struct InnerStruct {
    public static func makeOuter() -> OuterStruct { return OuterStruct(); }
    public static func makeInner() -> InnerStruct { return InnerStruct(); }
  }

  public func makeOther() -> OuterClass.InnerClass {
    return OuterClass.InnerClass();
  }

  public func makeInnermost() -> OuterClass.InnerClass.InnermostClass {
    return OuterClass.InnerClass.InnermostClass();
  }

  public func makeDeepest() -> OuterClass.InnerClass.InnermostClass.DeepestClass {
    return OuterClass.InnerClass.InnermostClass.DeepestClass();
  }
}
