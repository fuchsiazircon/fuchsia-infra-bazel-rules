# Copyright 2023 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

load("//cipd:defs.bzl", "cipd_repository")

def shac_deps():
    # Fetch the Shac tool
    cipd_repository(
        name = "shac",
        # build_file_content = "exports_files( glob([ \"*\"]))",
        build_file = "//manifests:shac.BUILD.bazel",
        cipd_bin = "@cipd_tool//:cipd",
        ensure_file = "//manifests:shac.ensure",
    )

    # TODO: Move this list somewhere else.
    tools = [
        "clang",
        "black",
        "buildifier",
    ]

    for t in tools:
        cipd_repository(
            name = t,
            build_file_content = "exports_files( glob([ \"*\"]))",
            cipd_bin = "@cipd_tool//:cipd",
            ensure_file = "//manifests:{name}.ensure".format(name = t),
        )

# ============================

ShacCheckListProvider = provider(
    fields = ["checks"],
)
