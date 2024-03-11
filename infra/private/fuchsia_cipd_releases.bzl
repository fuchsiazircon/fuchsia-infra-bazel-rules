# Copyright 2023 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

"""Define a set of targets we want to release to CIPD.
"""

load("@bazel_skylib//lib:paths.bzl", "paths")
load(":fuchsia_artifact_cipd_release.bzl", "fuchsia_artifact_cipd_release")
load(":fuchsia_debug_symbol_cipd_release.bzl", "fuchsia_debug_symbol_cipd_release")
load(
    ":providers.bzl",
    "FuchsiaCIPDManifestInfo",
    "FuchsiaCIPDReleaseInfo",
)

def fuchsia_cipd_releases(
        *,
        name,
        pkg,
        cipd_pkg_name_base,
        extra_content = {},
        asan_pkg = None):
    fuchsia_artifact_cipd_release(
        name = name + "_artifact",
        pkg_name = paths.join(cipd_pkg_name_base, "{cpu}"),
        deps = [
            pkg,
        ],
        extra_content = extra_content,
    )

    fuchsia_debug_symbol_cipd_release(
        name = name + "_debug_symbol",
        pkg_name = paths.join(cipd_pkg_name_base, "debug-symbols-" + "{cpu}"),
        deps = [
            pkg,
        ],
    )

    if asan_pkg:
        fuchsia_artifact_cipd_release(
            name = name + "_artifact-asan",
            pkg_name = paths.join(cipd_pkg_name_base, "{cpu}" + "-asan"),
            deps = [
                asan_pkg,
            ],
            extra_content = extra_content,
        )

        fuchsia_debug_symbol_cipd_release(
            name = name + "_debug_symbol-asan",
            pkg_name = paths.join(cipd_pkg_name_base, "debug-symbols-" + "{cpu}" + "-asan"),
            deps = [
                asan_pkg,
            ],
        )

    _fuchsia_cipd_releases(
        name = name,
        deps = [
            ":" + name + "_artifact",
            ":" + name + "_debug_symbol",
        ] + [] if not asan_pkg else [
            ":" + name + "_artifact-asan",
            ":" + name + "_debug_symbol-asan",
        ],
    )

    # TODO(chandarren): Soft transition downstream repos.
    native.alias(
        name = name + "_collector",
        actual = name,
        deprecation = ":%s_collector has been renamed to %s." % (name, name),
    )

def _fuchsia_cipd_releases_impl(ctx):
    cipd_manifests = [c[FuchsiaCIPDManifestInfo].manifest.path for c in ctx.attr.deps]
    return [
        DefaultInfo(
            files = depset(ctx.files.deps),
        ),
        FuchsiaCIPDReleaseInfo(manifests = cipd_manifests),
    ]

_fuchsia_cipd_releases = rule(
    implementation = _fuchsia_cipd_releases_impl,
    provides = [FuchsiaCIPDReleaseInfo],
    attrs = {
        "deps": attr.label_list(
            providers = [[FuchsiaCIPDManifestInfo]],
        ),
    },
)
