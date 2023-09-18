# Copyright 2023 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

load("checks/clang_format.star", "clang_format")
load("checks/clang_tidy.star", "clang_tidy")
load("checks/buildifier.star", "buildifier")
load("checks/black.star", "black")

entrypoints = {
    "clang_format": "checks/tools/clang_format",
    "clang_tidy": "checks/tools/clang_tidy",
    "buildifier": "checks/tools/buildifier",
    "black": "checks/tools/black",
}

def register_checks():
    shac.register_check(clang_format(entrypoints["clang_format"]))
    shac.register_check(clang_tidy(entrypoints["clang_tidy"]))
    shac.register_check(buildifier(entrypoints["buildifier"]))
    shac.register_check(black(entrypoints["black"]))
