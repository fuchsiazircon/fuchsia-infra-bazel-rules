# Copyright 2023 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

"""Exposes a utility function for merging test groups to `fuchsia_builder_group`."""

load("//infra/private:utils.bzl", "collect_runfiles")
load("//infra/private:providers.bzl", "FuchsiaTestGroupInfo")
load(":common.bzl", "generate_FuchsiaTestGroupInfo", "write_test_manifests")
load(":fuchsia_test_target.bzl", "FUCHSIA_TEST_TARGET")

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
        # The primary key to combine test groups.
        dimensions = tuple([group.exec_cpu, group.test_target.key, group.product_bundle] + group.experiments)
        if dimensions not in tests_by_dimensions:
            tests_by_dimensions[dimensions] = []
        tests_by_dimensions[dimensions].append(group)

    coalesed_test_groups = [
        generate_FuchsiaTestGroupInfo(
            ctx = ctx,
            name = ",".join([group.name for group in groups]),
            exec_cpu = groups[0].exec_cpu,
            test_target = groups[0].test_target,
            product_bundle = groups[0].product_bundle,
            experiments = groups[0].experiments,
            runfiles = [group.runfiles for group in groups],
            tests = [test for group in groups for test in group.tests],
        )
        for groups in tests_by_dimensions.values()
        if not ("no-schedule-vim3" in groups[0].experiments and groups[0].test_target.test_target == FUCHSIA_TEST_TARGET.VIM3)
    ]
    return coalesed_test_groups, [group.runfiles for group in coalesed_test_groups]
