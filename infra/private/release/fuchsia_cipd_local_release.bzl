# Copyright 2024 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

"""Tool to release artifacts to local CIPD directory."""

load(
    "@fuchsia_sdk//fuchsia/private:utils.bzl",
    "collect_runfiles",
    "wrap_executable",
)
load("//infra/private:providers.bzl", "FuchsiaCIPDManifestInfo")
load("//infra/private:utils.bzl", "get_project_execroot")

def _fuchsia_cipd_local_release_impl(ctx):
    release_manifest = ctx.attr.release_manifest[FuchsiaCIPDManifestInfo].manifest

    # We need to keep a path -> short_path mapping because the path we write in
    # cipd_manifest is a path, but the path we use in runfiles are short_path.
    # This mapping will help us locate the files inside the runfiles
    paths_mapping = {file.path: file.short_path for file in ctx.files.release_manifest}

    invocation, runner_runfiles = wrap_executable(
        ctx,
        ctx.attr._local_release_tool,
        "--manifest",
        release_manifest.short_path,
        "--execroot",
        get_project_execroot(ctx),
        "--paths-mapping",
        json.encode_indent(paths_mapping),
    )

    return [
        DefaultInfo(
            executable = invocation,
            runfiles = collect_runfiles(
                ctx,
                runner_runfiles,
                ctx.attr._local_release_tool,
                ctx.files.release_manifest,
            ),
        ),
    ]

fuchsia_cipd_local_release = rule(
    implementation = _fuchsia_cipd_local_release_impl,
    executable = True,
    attrs = {
        "release_manifest": attr.label(
            providers = [FuchsiaCIPDManifestInfo],
        ),
        "_local_release_tool": attr.label(
            executable = True,
            cfg = "exec",
            default = "//infra/tools:local_release",
        ),
    },
)
