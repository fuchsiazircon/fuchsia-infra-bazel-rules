# Copyright 2023 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

load(
    "//third_party/fuchsia-infra-bazel-rules/third_party/checks-starlark/register.star",
    "register_buildifier_format",
    "register_buildifier_lint",
)
load(
    "//third_party/fuchsia-infra-bazel-rules/third_party/shac-project/checks-cpp/register.star",
    "register_clang_format",
)

# TODO(b/301136767): Don't assume these shared shac checks are always located here.
shac_project = "third_party/fuchsia-infra-bazel-rules/third_party/shac-project"
vendor_dir = "third_party/fuchsia-infra-bazel-rules/shac/tools/vendor/"

register_clang_format(tool = vendor_dir + "clang_format")
register_buildifier_format(tool = vendor_dir + "buildifier")
register_buildifier_lint(tool = vendor_dir + "buildifier")
