# Copyright 2022 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

"""Rule to create a cipd_upload_manifest.json file which can be used by infra
to upload debug-symbols to CIPD.

Sample usage:
```
fuchsia_debug_symbol_cipd_release(
    name = "debug_symbol_cipd_release",
    deps = [
        "//src/fortune_teller:pkg",
    ],
)
```
"""

load("@bazel_skylib//lib:paths.bzl", "paths")

#TODO: make this provider public
load("@fuchsia_sdk//fuchsia/private:providers.bzl", "FuchsiaDebugSymbolInfo", "FuchsiaPackageInfo")
load("//infra/private:utils.bzl", "ASAN_ATTRS", "build_with_asan_transition", "get_project_execroot")
load("//infra/private:providers.bzl", "FuchsiaCIPDManifestInfo")

def _fuchsia_debug_symbol_cipd_release_impl(ctx):
    outfiles = []
    file_configs = []

    cpu = None
    for dep in ctx.attr.deps:
        package = dep[FuchsiaPackageInfo]
        build_id_dirs = [
            build_id_dir
            for build_id_dirs in dep[FuchsiaDebugSymbolInfo].build_id_dirs.values()
            for build_id_dir in build_id_dirs.to_list()
        ]
        file_configs.extend([
            {
                "source": paths.join(get_project_execroot(ctx), build_id_dir.path),
                "dest": ".",
            }
            for build_id_dir in build_id_dirs
        ])
        outfiles += build_id_dirs
        cpu = cpu or package.fuchsia_cpu
        if cpu != package.fuchsia_cpu:
            fail("fuchsia_cpu in all packages need to be the same.")

    cipd_manifest = ctx.actions.declare_file("%s_cipd_upload_manifest.json" % ctx.attr.name)
    ctx.actions.write(
        output = cipd_manifest,
        content = json.encode_indent({
            "pkg_name": ctx.attr.pkg_name.replace("{cpu}", cpu),
            "files": file_configs,
        }),
        is_executable = False,
    )

    return [
        DefaultInfo(files = depset(direct = [cipd_manifest] + outfiles)),
        FuchsiaCIPDManifestInfo(manifest = cipd_manifest),
    ]

_fuchsia_debug_symbol_cipd_release = rule(
    doc = "Create a cipd_upload_manifest.json which will be used for CIPD uploading.",
    implementation = _fuchsia_debug_symbol_cipd_release_impl,
    attrs = {
        "pkg_name": attr.string(
            mandatory = True,
            doc = "The package where the artifacts will be published to in CIPD. Example: fuchsia/drivers/backlight/debug-symbols-x64",
        ),
        "deps": attr.label_list(
            mandatory = True,
            allow_empty = False,
            doc = "Fuchsia packages which contains build_id_dir to upload.",
            providers = [[FuchsiaDebugSymbolInfo, FuchsiaPackageInfo]],
            cfg = build_with_asan_transition,
        ),
    } | ASAN_ATTRS,
)

def fuchsia_debug_symbol_cipd_release(*, tags = ["manual"], **kwargs):
    _fuchsia_debug_symbol_cipd_release(tags = tags, **kwargs)
