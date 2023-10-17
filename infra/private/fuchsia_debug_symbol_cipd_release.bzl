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
load("@fuchsia_sdk//fuchsia/private:providers.bzl", "FuchsiaPackageInfo")
load(
    ":providers.bzl",
    "FuchsiaCIPDManifestInfo",
)
load(":utils.bzl", "get_project_execroot")

def _fuchsia_debug_symbol_cipd_release(ctx):
    if len(ctx.attr.deps) == 0:
        fail("fuchsia_debug_symbol_cipd_release needs at least one dep")

    outfiles = []
    for dep in ctx.attr.deps:
        package_info = dep[FuchsiaPackageInfo]
        cpu = package_info.fuchsia_cpu
        build_id_dir = package_info.build_id_dir
        cipd_manifest = ctx.actions.declare_file("debug_symbols_cipd_upload_manifest.json")
        ctx.actions.write(
            output = cipd_manifest,
            content = json.encode_indent({
                "pkg_name": ctx.attr.pkg_name.replace("{cpu}", cpu),
                "files": [
                    {
                        "source": paths.join(get_project_execroot(ctx), build_id_dir.path),
                        "dest": ".",
                    },
                ],
            }),
            is_executable = False,
        )
        outfiles += [cipd_manifest, build_id_dir]

    return [
        DefaultInfo(files = depset(direct = outfiles)),
        FuchsiaCIPDManifestInfo(manifest = cipd_manifest),
    ]

fuchsia_debug_symbol_cipd_release = rule(
    doc = "Create a cipd_upload_manifest.json which will be used for CIPD uploading.",
    implementation = _fuchsia_debug_symbol_cipd_release,
    attrs = {
        "pkg_name": attr.string(
            mandatory = True,
            doc = "The package where the artifacts will be published to in CIPD. Example: fuchsia/drivers/backlight/debug-symbols-x64",
        ),
        "deps": attr.label_list(
            mandatory = True,
            doc = "Fuchsia packages which contains build_id_dir to upload.",
            providers = [
                FuchsiaPackageInfo,
            ],
        ),
    },
)
