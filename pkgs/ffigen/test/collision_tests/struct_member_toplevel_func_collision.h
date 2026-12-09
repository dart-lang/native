// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

void FindClass(void);

int Version;

struct Other {
  int x;
};

struct JniEnv {
  // Same name as a top-level function: shouldn't be renamed.
  void (*FindClass)(void);

  // Same name as a top-level global: shouldn't be renamed.
  int Version;

  // Same name as a type used in this struct: must be renamed, otherwise the
  // field would shadow the type.
  struct Other *Other;
};

union JniValue {
  // Unions get the same treatment as structs.
  int FindClass;
  int Version;
  struct Other *Other;
};
