# Copyright 2022 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

"""Defines the fuchsia_builder_group builddef."""

load(
    ":providers.bzl",
    "FuchsiaBuilderGroupInfo",
    "FuchsiaCIPDManifestInfo",
    "FuchsiaCIPDReleaseInfo",
    "FuchsiaTestGroupInfo",
)
load(
    ":utils.bzl",
    "collect_runfiles",
)
load("//infra/private/testing:fuchsia_tests.bzl", "merge_test_groups")
load("//infra/private/testing:common.bzl", "BUILDDEF")

def _fuchsia_builder_group_impl(ctx):
    test_groups = merge_test_groups(ctx, ctx.attr.test_groups)
    cipd_manifests = []
    for c in ctx.attr.cipd_uploads:
        if FuchsiaCIPDManifestInfo in c:
            cipd_manifests.append(c[FuchsiaCIPDManifestInfo].manifest.path)
        elif FuchsiaCIPDReleaseInfo in c:
            cipd_manifests += c[FuchsiaCIPDReleaseInfo].manifests

    manifest = ctx.actions.declare_file(ctx.label.name + "builder_manifest.json")
    ctx.actions.write(manifest, json.encode({
        "test_manifests": [test_groups.manifest.path],
        "cipd_manifests": cipd_manifests,
    }))

    return [
        DefaultInfo(
            files = depset(
                [manifest] + ctx.files.build_only + ctx.files.cipd_uploads,
            ),
            runfiles = collect_runfiles(ctx, manifest, test_groups.runfiles, ctx.attr.cipd_uploads),
        ),
        FuchsiaBuilderGroupInfo(manifest = manifest),
    ]

_fuchsia_builder_group = rule(
    implementation = _fuchsia_builder_group_impl,
    toolchains = ["@fuchsia_sdk//fuchsia:toolchain"],
    attrs = {
        "build_only": attr.label_list(
            doc = "A group of targets to be built",
        ),
        "test_groups": attr.label_list(
            doc = "A list of fuchsia_test_groups to spawn with this infra builder",
            providers = [FuchsiaTestGroupInfo],
        ),
        "cipd_uploads": attr.label_list(
            providers = [[FuchsiaCIPDManifestInfo], [FuchsiaCIPDReleaseInfo]],
        ),
    } | BUILDDEF.attrs,
)

def fuchsia_builder_group(**kwargs):
    _fuchsia_builder_group(testonly = True, **kwargs)
