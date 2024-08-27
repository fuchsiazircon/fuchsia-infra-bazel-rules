# Copyright 2022 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

"""Rule to create a cipd_upload_manifest.json file which can be used by infra to upload to CIPD.

Sample usage:
```
fuchsia_file_cipd_release(
    name = "file_cipd_release",
    files = [
        "//:file",
    ],
)
```
"""

load("@bazel_skylib//lib:paths.bzl", "paths")
load("//infra/private:providers.bzl", "FuchsiaCIPDManifestInfo")
load(
    "//infra/private:utils.bzl",
    "RELEASE_ATTRS",
    "collect_release_tags",
    "get_project_execroot",
)
load(":fuchsia_cipd_local_release.bzl", "fuchsia_cipd_local_release")

def _fuchsia_file_cipd_release_impl(ctx):
    file_configs = []

    for file in ctx.files.files:
        file_configs.append({
            "source": paths.join(get_project_execroot(ctx), file.path),
            "dest": file.basename,
        })

    cipd_manifest = ctx.actions.declare_file("%s_cipd_upload_manifest.json" % ctx.attr.name)
    ctx.actions.write(
        output = cipd_manifest,
        content = json.encode_indent({
            "pkg_name": ctx.attr.pkg_name,
            "files": file_configs,
            "tags": collect_release_tags(ctx),
        }),
        is_executable = False,
    )

    return [
        DefaultInfo(files = depset(direct = [cipd_manifest] + ctx.files.files)),
        FuchsiaCIPDManifestInfo(manifest = cipd_manifest),
    ]

_fuchsia_file_cipd_release = rule(
    doc = "Create a cipd_upload_manifest.json which will be used for CIPD uploading.",
    implementation = _fuchsia_file_cipd_release_impl,
    toolchains = ["@fuchsia_sdk//fuchsia:toolchain"],
    attrs = {
        "files": attr.label_list(
            mandatory = True,
            allow_files = True,
            doc = "Files to upload.",
        ),
    } | RELEASE_ATTRS,
)

def fuchsia_file_cipd_release(*, name, tags = ["manual"], **kwargs):
    _fuchsia_file_cipd_release(
        name = name,
        tags = tags,
        **kwargs
    )

    local_release_name = name + ".local_release"
    fuchsia_cipd_local_release(
        name = local_release_name,
<<<<<<< PATCH SET (2583ca [release] Support local release for directory like board con)
        release_manifests = [name],
=======
        release_manifest = name,
        tags = tags,
>>>>>>> BASE      (0cdd6d [test][release] Fix builddefs for pigweed.)
    )
