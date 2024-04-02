# Copyright 2024 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

vendor_dir = "shac/tools/vendor/"

load("third_party/shac-project/checks-cpp/register.star", "register_clang_format")
load("third_party/shac-project/checks-starlark/register.star", "register_buildifier_format", "register_buildifier_lint")

register_clang_format(tool = vendor_dir + "clang_format")
register_buildifier_format(tool = vendor_dir + "buildifier")
register_buildifier_lint(tool = vendor_dir + "buildifier")
