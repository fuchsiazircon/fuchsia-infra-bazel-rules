# Copyright 2022 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

# NOTE: This rule is currently being developed here to test against existing
# infrastructure configurations but it will eventually be moved into sdk-integration.

load(
    ":providers.bzl",
    "FuchsiaBuilderGroupInfo",
    "FuchsiaCIPDManifestInfo",
    "FuchsiaReleaseManifestsInfo",
    "FuchsiaTestsManifestInfo",
)
load(
    ":utils.bzl",
    "collect_runfiles",
)

def _fuchsia_builder_group_impl(ctx):
    test_manifests = [test[FuchsiaTestsManifestInfo].manifest.path for test in ctx.attr.test_groups]
    cipd_manifests = []
    for c in ctx.attr.cipd_uploads:
        if FuchsiaCIPDManifestInfo in c:
            cipd_manifests.append(c[FuchsiaCIPDManifestInfo].manifest.path)
        elif FuchsiaReleaseManifestsInfo in c:
            cipd_manifests += c[FuchsiaReleaseManifestsInfo].manifests

    manifest = ctx.actions.declare_file(ctx.label.name + "builder_manifest.json")
    ctx.actions.write(manifest, json.encode({
        "test_manifests": test_manifests,
        "cipd_manifests": cipd_manifests,
    }))

    return [
        DefaultInfo(
            files = depset(
                [manifest] + ctx.files.build_only + ctx.files.test_groups + ctx.files.cipd_uploads,
            ),
            runfiles = collect_runfiles(ctx, manifest, ctx.attr.test_groups, ctx.attr.cipd_uploads),
        ),
        FuchsiaBuilderGroupInfo(manifest = manifest),
    ]

_fuchsia_builder_group = rule(
    implementation = _fuchsia_builder_group_impl,
    attrs = {
        "build_only": attr.label_list(
            doc = "A group of targets to be built",
        ),
        "test_groups": attr.label_list(
            doc = "A group of fuchsia_test_groups to run",
            providers = [[FuchsiaTestsManifestInfo]],
        ),
        "cipd_uploads": attr.label_list(
            providers = [[FuchsiaCIPDManifestInfo], [FuchsiaReleaseManifestsInfo]],
        ),
    },
)

def fuchsia_builder_group(**kwargs):
    _fuchsia_builder_group(testonly = True, **kwargs)
