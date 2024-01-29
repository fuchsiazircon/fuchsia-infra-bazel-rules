# Copyright 2023 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

"""Defines a WORKSPACE rule, which is a prerequisite for using @fuchsia_infra rules."""

load("@bazel_tools//tools/build_defs/repo:utils.bzl", "maybe")
load("//cipd:defs.bzl", "cipd_repository", "cipd_tool_repository")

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

def fuchsia_infra_workspace(infra_repo_root = "third_party/fuchsia-infra-bazel-rules", **kwargs):
    _fuchsia_infra_workspace(
        name = "fuchsia_infra_workspace",
        **kwargs
    )

    maybe(
        repo_rule = native.local_repository,
        name = "com_google_protobuf",
        path = "%s/third_party/protobuf" % infra_repo_root,
    )

    maybe(
        repo_rule = native.local_repository,
        name = "io_bazel_rules_go",
        path = "%s/third_party/rules_go" % infra_repo_root,
    )

    maybe(
        repo_rule = native.local_repository,
        name = "rules_cc",
        path = "%s/third_party/rules_cc" % infra_repo_root,
    )

    maybe(
        repo_rule = native.local_repository,
        name = "rules_proto",
        path = "%s/third_party/rules_proto" % infra_repo_root,
    )

    maybe(
        repo_rule = cipd_tool_repository,
        name = "cipd_tool",
    )

    maybe(
        repo_rule = cipd_repository,
        name = "luci_auth",
        cipd_bin = "@cipd_tool//:cipd",
        ensure_file = "@fuchsia_infra//manifests:luci-auth.ensure",
        build_file_content = """\
exports_files(
    glob(["**"]),
)
""",
    )
