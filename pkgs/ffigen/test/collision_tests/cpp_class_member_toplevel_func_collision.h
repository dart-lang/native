// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

// C++ class methods can share a name with a top-level function or global,
// but must still avoid shadowing type names used in the class.
// https://github.com/dart-lang/native/issues/2850

extern "C" {

void FindClass(void);

int Version;

struct Other {
  int x;
};

}  // extern "C"

class JniEnv {
 public:
  // A user-declared destructor makes this a non-POD C++ class.
  JniEnv();
  ~JniEnv();
  void FindClass();
  int Version();
  struct Other* Other();
};
