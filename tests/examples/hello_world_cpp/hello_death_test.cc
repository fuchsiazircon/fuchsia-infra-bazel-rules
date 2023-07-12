// Copyright 2023 The Fuchsia Authors. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

#include <gtest/gtest.h>

TEST(HelloDeathTest, AddressSanitizerWorks) {
  ASSERT_DEATH(
      {
        // Volatile to suppress optimizations
        volatile int* p = new int;
        delete p;
        // Use after free!
        *p = 42;
      },
      "");
}
