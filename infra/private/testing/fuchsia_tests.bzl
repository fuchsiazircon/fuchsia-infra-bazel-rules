# Copyright 2023 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

"""Exposes a utility function for merging test groups to `fuchsia_builder_group`."""

load("//infra/private:providers.bzl", "FuchsiaBuilderGroupInfo", "FuchsiaTestGroupInfo")
load("//infra/private:utils.bzl", "collect_runfiles", "sum")
load(":common.bzl", "BUILDDEF", "generate_FuchsiaTestGroupInfo", "local_test_orchestration_executable", "test_group_primary_key", "write_test_manifests")

def merge_test_groups(ctx, test_group_targets):
    # Collect all test groups providers.
    test_groups = [test_group[FuchsiaTestGroupInfo] for test_group in test_group_targets]

    # Coalese test groups by their dimensions.
    test_groups, group_runfiles = _coalesce_test_groups(ctx, test_groups)

    # Write test group configurations and a high level manifest.
    test_manifest = write_test_manifests(ctx, *test_groups)

    return struct(
        manifest = test_manifest,
        runfiles = collect_runfiles(ctx, test_manifest, group_runfiles),
    )

def _coalesce_test_groups(ctx, test_groups):
    """Coalesces test groups with the same dimensions."""
    tests_by_dimensions = {}

    for group in test_groups:
        # The primary key used to combine test groups.
        dimensions = test_group_primary_key(ctx, group.environment)
        if dimensions not in tests_by_dimensions:
            tests_by_dimensions[dimensions] = []
        tests_by_dimensions[dimensions].append(group)

    coalesed_test_groups = [
        generate_FuchsiaTestGroupInfo(
            ctx = ctx,
            name = ",".join([group.name for group in groups]),
            environment = groups[0].environment,
            environment_setup = groups[0].environment_setup,
            runfiles = [group.runfiles for group in groups],
            tests = [test for group in groups for test in group.tests],
            timeout_secs = sum([group.timeout_secs for group in groups]),
        )
        for groups in tests_by_dimensions.values()
        if "schedule" in groups[0].environment.experiments
    ]
    return coalesed_test_groups, [group.runfiles for group in coalesed_test_groups]

def _fuchsia_all_test_impl(ctx):
    testing_manifest = ctx.attr.builder_group[FuchsiaBuilderGroupInfo].testing_manifest
    executable, executable_runfiles = local_test_orchestration_executable(ctx, testing_manifest)
    return [
        DefaultInfo(
            executable = executable,
            runfiles = collect_runfiles(
                ctx,
                ctx.attr.builder_group,
                executable_runfiles,
            ),
        ),
    ]

fuchsia_all_test = rule(
    implementation = _fuchsia_all_test_impl,
    doc = "Allows all of the sharded test_groups used in fuchsia_builder_groups to be tested sequentially.",
    attrs = {
        "builder_group": attr.label(
            doc = "A fuchsia_builder_group target.",
            providers = [FuchsiaBuilderGroupInfo],
            mandatory = True,
        ),
    } | BUILDDEF.attrs,
    test = True,
)
