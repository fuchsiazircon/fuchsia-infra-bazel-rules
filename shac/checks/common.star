# Copyright 2023 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

entrypoints = {
    "clang_format": "third_party/fuchsia-infra-bazel-rules/shac/tools/clang_format",
    "clang_tidy": "third_party/fuchsia-infra-bazel-rules/shac/tools/clang_tidy",
    "buildifier": "third_party/fuchsia-infra-bazel-rules/shac/tools/buildifier",
    "black": "third_party/fuchsia-infra-bazel-rules/shac/tools/black",
}

load("cpp/clang_format.star", "clang_format")
load("cpp/clang_tidy.star", "clang_tidy")
load("bazel/buildifier.star", "buildifier")
load("python/black.star", "black")

def register_checks():
    shac.register_check(clang_format(entrypoints["clang_format"]))
    shac.register_check(clang_tidy(entrypoints["clang_tidy"]))
    shac.register_check(buildifier(entrypoints["buildifier"]))
    shac.register_check(black(entrypoints["black"]))
