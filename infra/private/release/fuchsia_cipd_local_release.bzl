# Copyright 2024 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

"""Tool to release artifacts to local CIPD directory."""

load(
    "@rules_fuchsia//fuchsia/private:utils.bzl",
    "collect_runfiles",
    "wrap_executable",
)
load("//infra/private:providers.bzl", "FuchsiaCIPDManifestInfo")
load("//infra/private:utils.bzl", "get_project_execroot")

def _fuchsia_cipd_local_release_impl(ctx):
    release_manifests = []
    manifest_args = ["--manifest"]
    for manifest in ctx.attr.release_manifests:
        manifest = manifest[FuchsiaCIPDManifestInfo].manifest
        release_manifests.append(manifest)
        manifest_args.append(manifest.short_path)

    # We need to keep a path -> short_path mapping because the path we write in
    # cipd_manifest is a path, but the path we use in runfiles are short_path.
    # This mapping will help us locate the files inside the runfiles
    paths_mapping = {
        file.path: file.short_path
        for file in ctx.files.release_manifests
    }

    invocation, runner_runfiles = wrap_executable(
        ctx,
        ctx.attr._local_release_tool,
        "--execroot",
        get_project_execroot(ctx),
        "--paths-mapping",
        json.encode_indent(paths_mapping),
        *manifest_args
    )

    return [
        DefaultInfo(
            executable = invocation,
            runfiles = collect_runfiles(
                ctx,
                runner_runfiles,
                ctx.attr._local_release_tool,
                ctx.files.release_manifests,
            ),
        ),
    ]

fuchsia_cipd_local_release = rule(
    implementation = _fuchsia_cipd_local_release_impl,
    executable = True,
    attrs = {
        "release_manifests": attr.label_list(
            providers = [FuchsiaCIPDManifestInfo],
        ),
        "_local_release_tool": attr.label(
            executable = True,
            cfg = "exec",
            default = "//infra/tools:local_release",
        ),
    },
)
