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
load("@rules_fuchsia//fuchsia:private_defs.bzl", "FuchsiaBoardConfigInfo", "FuchsiaBoardInputBundleInfo", "FuchsiaBoardInputBundleSetInfo")
load("//infra/private:providers.bzl", "FuchsiaCIPDManifestInfo")
load(
    "//infra/private:utils.bzl",
    "RELEASE_ATTRS",
    "collect_release_tags",
    "get_project_execroot",
)

def _fuchsia_assembly_configuration_cipd_release_impl(ctx):
    outfiles = []
    upload_directory = ""
    if FuchsiaBoardConfigInfo in ctx.attr.dir:
        upload_directory = paths.dirname(ctx.attr.dir[FuchsiaBoardConfigInfo].directory)

    if FuchsiaBoardInputBundleInfo in ctx.attr.dir:
        upload_directory = ctx.attr.dir[FuchsiaBoardInputBundleInfo].directory

    if FuchsiaBoardInputBundleSetInfo in ctx.attr.dir:
        upload_directory = ctx.attr.dir[FuchsiaBoardInputBundleSetInfo].directory

    source = paths.join(get_project_execroot(ctx), upload_directory)
    file_configs = [{
        "source": source,
        "dest": paths.basename(source),
    }]

    for src, dest in ctx.attr.extra_content.items():
        files_list = src[DefaultInfo].files.to_list()
        if not dest.endswith("/") and len(files_list) > 1:
            fail("To map multiple files in %s, the content mapping %s should end with a slash to indicate a directory." % (ctx.label.name, dest))

        if dest.startswith("/"):
            dest = dest[1:]

        for f in files_list:
            d = dest
            if dest.endswith("/"):
                d = d + f.basename

            outfiles.append(f)
            file_configs.append({
                "source": paths.join(get_project_execroot(ctx), f.path),
                "dest": d,
            })

    # Write cipd upload manifest.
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
        DefaultInfo(
            files = depset([
                cipd_manifest,
            ] + ctx.files.dir + outfiles),
        ),
        FuchsiaCIPDManifestInfo(manifest = cipd_manifest),
    ]

_fuchsia_assembly_configuration_cipd_release = rule(
    doc = "Create a cipd_upload_manifest.json which will be used for CIPD uploading.",
    implementation = _fuchsia_assembly_configuration_cipd_release_impl,
    toolchains = ["@rules_fuchsia//fuchsia/toolchains:sdk"],
    attrs = {
        "dir": attr.label(
            mandatory = True,
            doc = "Directory to upload.",
            providers = [[FuchsiaBoardConfigInfo], [FuchsiaBoardInputBundleInfo], [FuchsiaBoardInputBundleSetInfo]],
        ),
        "extra_content": attr.label_keyed_string_dict(
            doc = """A map of dependencies and their destination in the CIPD package.
                     If a destination ends with a slash, it is assumed to be a directory""",
            mandatory = False,
            allow_files = True,
        ),
    } | RELEASE_ATTRS,
)

def fuchsia_assembly_configuration_cipd_release(*, tags = ["manual"], **kwargs):
    _fuchsia_assembly_configuration_cipd_release(tags = tags, **kwargs)
