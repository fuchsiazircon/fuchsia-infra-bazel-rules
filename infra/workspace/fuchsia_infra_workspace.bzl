# Copyright 2023 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

"""Defines a WORKSPACE rule, which is a prerequisite for using @fuchsia_infra rules."""

load("@bazel_tools//tools/build_defs/repo:http.bzl", "http_archive")
load("@bazel_tools//tools/build_defs/repo:utils.bzl", "maybe")

def _fuchsia_infra_workspace_impl(ctx):
    ctx.file("BUILD.bazel", "")

    # See https://bazel.build/docs/output_directories.
    ctx.file(
        "workspace_info.bzl",
        """WORKSPACE_OUTPUT_BASE = "{output_base}"
""".format(
            output_base = ctx.path("../.."),
        ),
    )

_fuchsia_infra_workspace = repository_rule(
    doc = """
Adds @fuchsia_infra_workspace//:workspace_info.bzl.

This is required to use the build rules in @fuchsia_infra.
""",
    implementation = _fuchsia_infra_workspace_impl,
)

def fuchsia_infra_workspace(**kwargs):
    maybe(
        name = "rules_python",
        repo_rule = http_archive,
        sha256 = "a3a6e99f497be089f81ec082882e40246bfd435f52f4e82f37e89449b04573f6",
        strip_prefix = "rules_python-0.10.2",
        url = "https://github.com/bazelbuild/rules_python/archive/refs/tags/0.10.2.tar.gz",
    )

    _fuchsia_infra_workspace(
        name = "fuchsia_infra_workspace",
        **kwargs
    )
