# Copyright 2022 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

"""Defines the fuchsia_builder_group builddef."""

load("//infra/private/testing:common.bzl", "BUILDDEF")
load("//infra/private/testing:fuchsia_tests.bzl", "fuchsia_all_test", "merge_test_groups")
load(
    ":providers.bzl",
    "FuchsiaBuilderGroupInfo",
    "FuchsiaCIPDManifestInfo",
    "FuchsiaCIPDReleaseInfo",
    "FuchsiaTestGroupInfo",
)
load(":utils.bzl", "collect_runfiles")

def _compilation_mode_transition_impl(settings, attr):
    # This transition sets the compilation mode for all targets in the builder.
    # This lets projects set the compliation mode option directly on the target
    # and prevents us from defaulting to `fastbuild`.
    key_comp_mode = "//command_line_option:compilation_mode"

    # Don't modify the build configuration when inheriting `compilation_mode`
    # (eg: `bazel build //:infra -c dbg`).
    # Note, compilation mode will always be set so we check if the default value
    # provided and ignore it. This has the downside that you cannot run a command
    # like bazel build //:infra -c fastbuild but this is not a use case that we
    # need to support since our releases should either be dbg or opt.
    if str(settings[key_comp_mode]) != "fastbuild":
        return {}

    # Use the target-specified or default (`opt`) `complication_mode` value.
    return {key_comp_mode: attr.compilation_mode}

_compilation_mode_transition = transition(
    implementation = _compilation_mode_transition_impl,
    inputs = ["//command_line_option:compilation_mode"],
    outputs = ["//command_line_option:compilation_mode"],
)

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
        "testing_manifest": test_groups.manifest.path,
        "cipd_manifests": cipd_manifests,
    }))

    return [
        DefaultInfo(
            files = depset(
                [manifest] + ctx.files.build_only + ctx.files.cipd_uploads,
            ),
            runfiles = collect_runfiles(ctx, manifest, test_groups.runfiles, ctx.attr.cipd_uploads),
        ),
        FuchsiaBuilderGroupInfo(
            manifest = manifest,
            testing_manifest = test_groups.manifest,
        ),
        OutputGroupInfo(builder_manifest = depset([manifest])),
    ]

_fuchsia_builder_group = rule(
    implementation = _fuchsia_builder_group_impl,
    toolchains = ["@rules_fuchsia//fuchsia/toolchains:sdk"],
    cfg = _compilation_mode_transition,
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
        "compilation_mode": attr.string(
            doc = "The default compilation mode to build all builder targets with. Defaults to opt.",
            values = ["opt", "dbg", "fastbuild"],
        ),
        "_allowlist_function_transition": attr.label(
            default = "@bazel_tools//tools/allowlists/function_transition_allowlist",
        ),
    } | BUILDDEF.attrs,
)

def fuchsia_builder_group(
        *,
        name,
        build_only = [],
        test_groups = [],
        cipd_uploads = [],
        compilation_mode = "opt",
        tags = None,
        testing_size = "large",
        testing_timeout = None,
        **kwargs):
    _fuchsia_builder_group(
        name = name,
        build_only = build_only,
        test_groups = test_groups,
        cipd_uploads = cipd_uploads,
        compilation_mode = compilation_mode,
        testonly = True,
        tags = tags or [],
        **kwargs
    )

    fuchsia_all_test(
        name = "%s.test_all" % name,
        builder_group = name,
        tags = ["manual"] if (tags == None) else tags,
        size = testing_size,
        timeout = testing_timeout,
        **kwargs
    )
