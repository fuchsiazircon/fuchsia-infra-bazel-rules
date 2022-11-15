# Copyright 2022 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

# NOTE: This rule is currently being developed here to test against existing
# infrastructure configurations but it will eventually be moved into sdk-integration.

load(
    ":providers.bzl",
    "FuchsiaBuilderGroupInfo",
    "FuchsiaCIPDManifestInfo",
    "FuchsiaTestsManifestInfo",
)

def _fuchsia_builder_group_impl(ctx):
    test_manifests = [test[FuchsiaTestsManifestInfo].manifest.path for test in ctx.attr.test_groups]
    cipd_manifests = [c[FuchsiaCIPDManifestInfo].manifest.path for c in ctx.attr.cipd_uploads]

    manifest = ctx.actions.declare_file(ctx.label.name + "builder_manifest.json")
    ctx.actions.write(manifest, json.encode({
        "test_manifests": test_manifests,
        "cipd_manifests": cipd_manifests,
    }))

    return [
        DefaultInfo(
            files = depset(
                [manifest] + ctx.files.test_groups + ctx.files.cipd_uploads,
                transitive =
                    [test[DefaultInfo].default_runfiles.files for test in ctx.attr.test_groups] +
                    [c[DefaultInfo].default_runfiles.files for c in ctx.attr.cipd_uploads],
            ),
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
            providers = [[FuchsiaCIPDManifestInfo]],
        ),
    },
)

def fuchsia_builder_group(**kwargs):
    _fuchsia_builder_group(testonly = True, **kwargs)
