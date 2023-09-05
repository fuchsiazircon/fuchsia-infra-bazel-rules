# Copyright 2023 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

"""Define a set of targets we want to release to CIPD.
"""

load(":fuchsia_artifact_cipd_release.bzl", "fuchsia_artifact_cipd_release")
load(":fuchsia_debug_symbol_cipd_release.bzl", "fuchsia_debug_symbol_cipd_release")
load("@bazel_skylib//lib:paths.bzl", "paths")

#TODO: make this provider public
load("@fuchsia_sdk//fuchsia/private:providers.bzl", "FuchsiaPackageInfo")
load(
    ":providers.bzl",
    "FuchsiaCIPDManifestInfo",
    "FuchsiaReleaseManifestsInfo",
)

def fuchsia_cipd_releases(
        name,
        pkg,
        cipd_pkg_name_base,
        extra_content,
        asan_pkg = None):
    cpu = "x64"
    # When we can propagate cpu info in FuchsiaPackageInfo, use this line instead
    # cpu = pkg[FuchsiaPackageInfo].cpu

    fuchsia_artifact_cipd_release(
        name = name + "_artifact",
        pkg_name = paths.join(cipd_pkg_name_base, cpu),
        deps = [
            pkg,
        ],
        extra_content = extra_content,
    )

    fuchsia_debug_symbol_cipd_release(
        name = name + "_debug_symbol",
        pkg_name = paths.join(cipd_pkg_name_base, "debug-symbols-" + cpu),
        deps = [
            pkg,
        ],
    )

    if asan_pkg:
        fuchsia_artifact_cipd_release(
            name = name + "_artifact-asan",
            pkg_name = paths.join(cipd_pkg_name_base, cpu + "-asan"),
            deps = [
                asan_pkg,
            ],
            extra_content = extra_content,
        )

        fuchsia_debug_symbol_cipd_release(
            name = name + "_debug_symbol-asan",
            pkg_name = paths.join(cipd_pkg_name_base, "debug-symbols-" + cpu + "-asan"),
            deps = [
                asan_pkg,
            ],
        )

    _fuchsia_cipd_releases(
        name = name + "_collector",
        deps = [
            ":" + name + "_artifact",
            ":" + name + "_debug_symbol",
        ] + [] if not asan_pkg else [
            ":" + name + "_artifact-asan",
            ":" + name + "_debug_symbol-asan",
        ],
    )

def _fuchsia_cipd_releases_impl(ctx):
    cipd_manifests = [c[FuchsiaCIPDManifestInfo].manifest.path for c in ctx.attr.deps]
    return [
        DefaultInfo(
            files = depset(ctx.files.deps),
        ),
        FuchsiaReleaseManifestsInfo(manifests = cipd_manifests),
    ]

_fuchsia_cipd_releases = rule(
    implementation = _fuchsia_cipd_releases_impl,
    provides = [FuchsiaReleaseManifestsInfo],
    attrs = {
        "deps": attr.label_list(
            providers = [[FuchsiaCIPDManifestInfo]],
        ),
    },
)
