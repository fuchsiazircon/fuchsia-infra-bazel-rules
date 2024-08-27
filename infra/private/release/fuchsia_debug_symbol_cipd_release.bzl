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
load("//infra/private:providers.bzl", "FuchsiaCIPDManifestInfo")
load(
    "//infra/private:utils.bzl",
    "ASAN_ATTRS",
    "RELEASE_ATTRS",
    "build_with_asan_transition",
    "collect_release_tags",
    "get_project_execroot",
)
load(":fuchsia_cipd_local_release.bzl", "fuchsia_cipd_local_release")

def _fuchsia_debug_symbol_cipd_release_impl(ctx):
    # Validate consistent CPUs across deps.
    cpus = {
        dep[FuchsiaPackageInfo].fuchsia_cpu: str(dep.label)
        for dep in ctx.attr.deps
    }
    if len(cpus.keys()) != 1:
        fail("fuchsia_cpu in all packages need to be the same. Got %s" % cpus)
    cpu = cpus.keys()[0]

    # Collect all .build-id dirs across all deps.
    build_id_dirs = [
        build_id_dir
        for dep in ctx.attr.deps
        for dep_build_id_dirs in dep[FuchsiaDebugSymbolInfo].build_id_dirs.values()
        for build_id_dir in dep_build_id_dirs.to_list()
    ]

    # Merge all .build-id dirs into a single .build-id dir.
    # This is needed since the infra recipe cannot perform the merging for us.
    merged_build_id_dir = ctx.actions.declare_directory("%s.build-id" % ctx.attr.name)
    ctx.actions.run(
        inputs = build_id_dirs,
        outputs = [merged_build_id_dir],
        executable = ctx.executable._merge_debug_symbols_tool,
        arguments = [
            "--out",
            merged_build_id_dir.path,
        ] + [
            build_id_dir.path
            for build_id_dir in build_id_dirs
        ],
        mnemonic = "MergeDebugSymbols",
    )

    # Write cipd upload manifest.
    cipd_manifest = ctx.actions.declare_file("%s_cipd_upload_manifest.json" % ctx.attr.name)
    ctx.actions.write(
        output = cipd_manifest,
        content = json.encode_indent({
            "pkg_name": ctx.attr.pkg_name.replace("{cpu}", cpu),
            "files": [{
                "source": paths.join(get_project_execroot(ctx), merged_build_id_dir.path),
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
                merged_build_id_dir,
            ] + build_id_dirs),
        ),
        FuchsiaCIPDManifestInfo(manifest = cipd_manifest),
    ]

_fuchsia_debug_symbol_cipd_release = rule(
    doc = "Create a cipd_upload_manifest.json which will be used for CIPD uploading.",
    implementation = _fuchsia_debug_symbol_cipd_release_impl,
    toolchains = ["@fuchsia_sdk//fuchsia:toolchain"],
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
        "_merge_debug_symbols_tool": attr.label(
            doc = "The command used to merge .build-id directories.",
            default = "//infra/tools:merge_debug_symbols",
            executable = True,
            cfg = "exec",
        ),
    } | ASAN_ATTRS | RELEASE_ATTRS,
)

def fuchsia_debug_symbol_cipd_release(*, name, tags = ["manual"], **kwargs):
    _fuchsia_debug_symbol_cipd_release(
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
