// ObjC methods can share a name with a top-level function or global, but must
// still avoid shadowing type names.
// https://github.com/dart-lang/native/issues/2850

#import <Foundation/Foundation.h>

typedef struct {
  int x;
} Other;

void FindClass(void);
void ChildFunc(void);
void CategoryFunc(void);
void ProtocolFunc(void);

extern int Version;

@interface ObjCCollisionBase : NSObject
- (void)FindClass;
- (int)Version;
// The param is named after a top-level function.
- (void)useParam:(int)FindClass;
// The method is named after a type.
- (int)Other;
@end

@interface ObjCCollisionChild : ObjCCollisionBase
- (void)ChildFunc;
@end

@interface ObjCCollisionBase (ObjCCollisionCat)
- (void)CategoryFunc;
@end

@protocol ObjCCollisionProtocol
- (void)ProtocolFunc;
@end
