# Copyright 2023 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

# TODO(b/301136767): Don't assume these shared shac checks are always located here.
# Generate this file.
tools_dir = "third_party/fuchsia-infra-bazel-rules/shac/tools/"
vendor_dir = tools_dir + "vendor/"

entrypoints = {
    "clang_format": vendor_dir + "clang_format",
    "clang_tidy": vendor_dir + "clang_tidy",
    "buildifier": vendor_dir + "buildifier",
    "black": vendor_dir + "black",
    "json": tools_dir + "json-fmt.py",
}

load("cpp/clang_format.star", "clang_format")
load("cpp/clang_tidy.star", "clang_tidy")
load("bazel/buildifier.star", "buildifier")
load("python/black.star", "black")
load("json/json.star", "json_formatter")

def register_checks():
    shac.register_check(clang_format(entrypoints["clang_format"]))
    shac.register_check(clang_tidy(entrypoints["clang_tidy"]))
    shac.register_check(buildifier(entrypoints["buildifier"]))
    shac.register_check(black(entrypoints["black"]))
    shac.register_check(json_formatter(entrypoints["json"]))
