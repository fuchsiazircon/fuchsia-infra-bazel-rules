# Copyright 2024 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

"""Rule to create a cipd_upload_manifest.json file which can be used by infra
to upload assembly configurations to CIPD.

Sample usage:
```
fuchsia_assembly_configuration_cipd_release(
    name = "board_cipd_release",
    dir = "//src/board:vim3",
)
```
"""

load("@bazel_skylib//lib:paths.bzl", "paths")
load("@fuchsia_sdk//fuchsia/private/assembly:providers.bzl", "FuchsiaBoardConfigInfo", "FuchsiaBoardInputBundleInfo")
load("//infra/private:providers.bzl", "FuchsiaCIPDManifestInfo")
load(
    "//infra/private:utils.bzl",
    "RELEASE_ATTRS",
    "collect_release_tags",
    "get_project_execroot",
)

def _fuchsia_assembly_configuration_cipd_release_impl(ctx):
    upload_directory = ""
    if FuchsiaBoardConfigInfo in ctx.attr.dir:
        upload_directory = paths.dirname(ctx.attr.dir[FuchsiaBoardConfigInfo].config)

    if FuchsiaBoardInputBundleInfo in ctx.attr.dir:
        upload_directory = ctx.attr.dir[FuchsiaBoardInputBundleInfo].config.path

    # Write cipd upload manifest.
    cipd_manifest = ctx.actions.declare_file("%s_cipd_upload_manifest.json" % ctx.attr.name)
    ctx.actions.write(
        output = cipd_manifest,
        content = json.encode_indent({
            "pkg_name": ctx.attr.pkg_name,
            "files": [{
                "source": paths.join(get_project_execroot(ctx), upload_directory),
                "dest": ".",
            }],
            "tags": collect_release_tags(ctx),
        }),
        is_executable = False,
    )

    return [
        DefaultInfo(
            files = depset([
                cipd_manifest,
            ] + ctx.files.dir),
        ),
        FuchsiaCIPDManifestInfo(manifest = cipd_manifest),
    ]

_fuchsia_assembly_configuration_cipd_release = rule(
    doc = "Create a cipd_upload_manifest.json which will be used for CIPD uploading.",
    implementation = _fuchsia_assembly_configuration_cipd_release_impl,
    toolchains = ["@fuchsia_sdk//fuchsia:toolchain"],
    attrs = {
        "dir": attr.label(
            mandatory = True,
            doc = "Directory to upload.",
            providers = [[FuchsiaBoardConfigInfo], [FuchsiaBoardInputBundleInfo]],
        ),
    } | RELEASE_ATTRS,
)

def fuchsia_assembly_configuration_cipd_release(*, tags = ["manual"], **kwargs):
    _fuchsia_assembly_configuration_cipd_release(tags = tags, **kwargs)
