# Copyright 2022 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

"""Project-wide testing build rules."""

load("@fuchsia_infra_workspace//:workspace_info.bzl", "WORKSPACE_OUTPUT_BASE")

#TODO: Make this not private
load("@fuchsia_sdk//fuchsia/private:providers.bzl", "FuchsiaPackageInfo", "FuchsiaRunnableInfo")
load(
    ":providers.bzl",
    "FuchsiaTestGroupInfo",
    "FuchsiaTestsManifestInfo",
)
load(
    ":utils.bzl",
    "collect_runfiles",
    "filter",
    "get_project_execroot",
    "get_target_execroot",
    "stub_executable",
)

FUCHSIA_TEST_TARGET = struct(
    HOST = "host",
    QEMU = "qemu",
    VIM3 = "Vim3",
)

_FUCHSIA_CPUS = struct(
    x64 = "x86_64",
    arm64 = "arm64",
)

_FUCHSIA_CPU_FOR_TEST_TARGET = {
    FUCHSIA_TEST_TARGET.VIM3: _FUCHSIA_CPUS.arm64,
}

def _is_valid_test_type(device_type):
    return device_type in [getattr(FUCHSIA_TEST_TARGET, k) for k in dir(FUCHSIA_TEST_TARGET)]

def _is_host_test(device_type):
    return device_type == FUCHSIA_TEST_TARGET.HOST

def _is_target_test(device_type):
    return not _is_host_test(device_type)

def _is_emulator_test(device_type):
    return device_type == FUCHSIA_TEST_TARGET.QEMU

def _is_hardware_test(device_type):
    return not _is_host_test(device_type) and not _is_emulator_test(device_type)

def _build_with_asan_transition_impl(settings, attr):
    current_features = settings["//command_line_option:features"]

    # Don't add asan.
    if not attr.asan_enabled:
        return {}

    # Don't add asan twice.
    if "asan" in current_features:
        return {}

    return {"//command_line_option:features": current_features + ["asan"]}

build_with_asan_transition = transition(
    implementation = _build_with_asan_transition_impl,
    inputs = ["//command_line_option:features"],
    outputs = ["//command_line_option:features"],
)

def _validate_direct_dependency(ctx, dep):
    sdk = ctx.toolchains["@fuchsia_sdk//fuchsia:toolchain"]
    device_type = ctx.attr.device_type

    if FuchsiaRunnableInfo in dep:
        # We cannot run `fuchsia_package`, only `fuchsia_test_package`.
        if not dep[FuchsiaRunnableInfo].is_test:
            fail("%s is not a test" % dep)

        # `fuchsia_test_package` cannot be run against host.
        if _is_host_test(device_type):
            fail("%s is incompatible with `FUCHSIA_TEST_TARGET.HOST`" % dep)

    # `fuchsia_test_package` must be built against the correct cpu architecture.
    if FuchsiaPackageInfo in dep:
        if _is_emulator_test(device_type):
            expected_cpu = getattr(_FUCHSIA_CPUS, sdk.exec_cpu)
        else:
            expected_cpu = _FUCHSIA_CPU_FOR_TEST_TARGET.get(device_type, None)
        actual_cpu = dep[FuchsiaPackageInfo].fuchsia_cpu
        if expected_cpu and expected_cpu != actual_cpu:
            fail("%s (cpu %s) is incompatible with `FUCHSIA_TEST_TARGET.%s` (cpu %s)" % (
                dep,
                actual_cpu,
                device_type.upper(),
                expected_cpu,
            ))

def _fuchsia_group_test_impl(ctx):
    sdk = ctx.toolchains["@fuchsia_sdk//fuchsia:toolchain"]
    tests = []
    for dep in ctx.attr.deps:
        _validate_direct_dependency(ctx, dep)
        tests.append(struct(
            name = str(dep.label),
            executable = dep[DefaultInfo].files_to_run.executable,
            execroot = get_target_execroot(ctx, dep),
        ))
    runfiles = [ctx.attr.deps]

    # Common runfiles for testing on fuchsia.
    if _is_target_test(ctx.attr.device_type):
        runfiles += [
            sdk.ffx,
            sdk.sdk_manifest,

            # Needed for ffx log.
            sdk.symbolizer,
            sdk.symbolizer_manifest,
            sdk.symbol_index_config,
        ]

    # Needed to launch an emulator.
    if _is_emulator_test(ctx.attr.device_type):
        runfiles += [
            sdk.aemu_runfiles,
            sdk.fvm,
            sdk.fvm_manifest,
            sdk.zbi,
            sdk.zbi_manifest,
        ]
    runfiles = collect_runfiles(ctx, runfiles)
    return [
        FuchsiaTestGroupInfo(
            name = str(ctx.label),
            exec_cpu = sdk.exec_cpu,
            device_type = ctx.attr.device_type,
            product_bundle = ctx.attr.product_bundle or None,
            runfiles = runfiles,
            tests = tests,
        ),
        DefaultInfo(
            runfiles = runfiles,
            executable = stub_executable(ctx),
        ),
    ]

_fuchsia_group_test = rule(
    implementation = _fuchsia_group_test_impl,
    doc = """Defines a collection of tests to be run together in a shared environment.""",
    toolchains = ["@fuchsia_sdk//fuchsia:toolchain"],
    attrs = {
        "device_type": attr.string(
            doc = "Specify a `FUCHSIA_TEST_TARGET` to run the tests on.",
        ),
        # TODO(https://fxbug.dev/106473): Product bundles should already be
        # fetched after checkout.
        "product_bundle": attr.string(
            doc = "Specify a product bundle name in order to launch an emulator for these tests.",
        ),
        "deps": attr.label_list(
            doc = "The tests to include in this test group.",
            cfg = build_with_asan_transition,
        ),
        "asan_enabled": attr.bool(
            doc = "Determines if the tests in this group should run under ASAN. Defaults to False",
            default = False,
        ),
        "_allowlist_function_transition": attr.label(
            default = "@bazel_tools//tools/allowlists/function_transition_allowlist",
        ),
    },
    test = True,
)

def fuchsia_test_group(*, name, device_type = None, product_bundle = None, tags = [], **kwargs):
    # TODO(chandarren): Rename `device_type` to `test_target` and make it mandatory.
    if not device_type:
        device_type = FUCHSIA_TEST_TARGET.QEMU if product_bundle else FUCHSIA_TEST_TARGET.HOST
    if not _is_valid_test_type(device_type):
        fail("Invalid device type. Please use devices from the `FUCHSIA_TEST_TARGET` struct.")
    if _is_host_test(device_type) and product_bundle:
        fail("`product_bundle` is incompatible for host tests.")
    elif _is_target_test(device_type) and not product_bundle:
        fail("`product_bundle` must be specified for target-side tests.")

    _fuchsia_group_test(
        name = name,
        device_type = device_type,
        product_bundle = product_bundle,
        tags = tags + ["manual"],
        **kwargs
    )

def _coalesce_test_groups(ctx, test_groups):
    """Coalesces test groups with the same dimensions."""
    tests_by_dimensions = {}

    for group in test_groups:
        # The primary key to combine test groups.
        dimensions = (group.exec_cpu, group.device_type, group.product_bundle)
        if dimensions not in tests_by_dimensions:
            tests_by_dimensions[dimensions] = []
        tests_by_dimensions[dimensions].append(group)

    def merge_groups(groups):
        # Declare a test group manifest for each merged test group.
        manifest = ctx.actions.declare_file(
            "%s_%s_%s_%s.json" % (
                ctx.attr.name,
                groups[0].exec_cpu,
                groups[0].device_type,
                groups[0].product_bundle or "host",
            ),
        )
        return FuchsiaTestGroupInfo(
            name = ",".join([group.name for group in groups]),
            exec_cpu = groups[0].exec_cpu,
            device_type = groups[0].device_type,
            product_bundle = groups[0].product_bundle,
            runfiles = collect_runfiles(
                ctx,
                [group.runfiles for group in groups],
                ctx.attr._run_test_group_tool,
                manifest,
            ),
            manifest = manifest,
            tests = [test for group in groups for test in group.tests],
        )

    coalesed_test_groups = [merge_groups(groups) for groups in tests_by_dimensions.values()]
    return coalesed_test_groups, [group.runfiles for group in coalesed_test_groups]

def _write_test_manifests(ctx, test_groups):
    """Serializes and writes test group configurations and a high level manifest."""

    # Create the global test manifest.
    test_manifest = ctx.actions.declare_file("%s.json" % ctx.attr.name)

    # Write the global test manifest.
    ctx.actions.write(test_manifest, json.encode_indent(filter({
        "root_dir": WORKSPACE_OUTPUT_BASE,
        "test_groups": [{
            "exec_dir": get_project_execroot(ctx),
            "name": group.name,
            "scheduling_dimensions": _scheduling_dimensions(group),
            # Get the absolute path for all dependency runfiles.
            # If a runfile MANIFEST is specified, include its parent runfiles
            # directory (which contains the target's execroot).
            "runfiles": [
                get_project_execroot(ctx) + "/" + (
                    file.dirname if file.basename == "MANIFEST" else file.path
                )
                for file in group.runfiles.files.to_list()
            ],
            "command": [
                ctx.executable._run_test_group_tool.path,
                "--manifest",
                group.manifest.path,
            ],
            # TODO(https://fxbug.dev/106472): Don't hard code.
            "timeout_secs": 3600,
        } for group in test_groups],
    })))

    # Write each test group's manifest.
    sdk = ctx.toolchains["@fuchsia_sdk//fuchsia:toolchain"]
    for group in test_groups:
        ctx.actions.write(group.manifest, json.encode_indent(filter({
            "ffx": group.product_bundle and sdk.ffx.path,
            "product_bundle": group.product_bundle,
            "device_type": group.device_type,
            "tests": [{
                "name": test.name,
                "executable": test.executable.short_path,
                "execroot": test.execroot,
                # TODO(https://fxbug.dev/106472): Don't hard code.
                "timeout_secs": 600,
            } for test in group.tests],
        })))

    # Return all manifests.
    return test_manifest

def _scheduling_dimensions(group):
    if _is_host_test(group.device_type):
        # TODO(fxbug.dev/106189): Support running tests on Mac, not just Linux.
        return {
            "os": "Linux",
            "cpu": group.exec_cpu,
        }
    elif _is_emulator_test(group.device_type):
        return {
            "kvm": "1",
            "os": "Linux",
            "cpu": group.exec_cpu,
        }
    elif _is_hardware_test(group.device_type):
        return {
            "device_type": group.device_type,
            "fastboot_enabled": "1",
        }
    else:
        fail("Unrecognized device type %s" % group.device_type)

def _fuchsia_tests_executable(ctx, test_manifest):
    """Generates an executable capable of running the test manifest."""

    # Generate an executable for running the test groups.
    executable = ctx.actions.declare_file("run_%s.sh" % ctx.attr.name)

    ctx.actions.write(
        executable,
        """#!/bin/bash
        %s --manifest %s $@""" % (
            WORKSPACE_OUTPUT_BASE + "/" + get_project_execroot(ctx) + "/" + ctx.executable._run_tests_tool.path,
            WORKSPACE_OUTPUT_BASE + "/" + get_project_execroot(ctx) + "/" + test_manifest.path,
        ),
        is_executable = True,
    )

    # Collect runfiles for the executable.
    runfiles = collect_runfiles(
        ctx,
        executable,
        test_manifest,
        ctx.attr._run_tests_tool,
    )
    return executable, runfiles

def _fuchsia_tests_impl(ctx):
    # Collect all test groups.
    test_groups = [test_group[FuchsiaTestGroupInfo] for test_group in ctx.attr.deps]

    # Coalese test groups by their dimensions.
    test_groups, group_runfiles = _coalesce_test_groups(ctx, test_groups)

    # Write test group configurations and a high level manifest.
    test_manifest = _write_test_manifests(ctx, test_groups)

    # Generate the fuchsia_tests executable.
    executable, executable_runfiles = _fuchsia_tests_executable(ctx, test_manifest)

    return [
        DefaultInfo(
            executable = executable,
            files = depset(
                [test_manifest] + [
                    group.manifest
                    for group in test_groups
                ] + [executable],
            ),
            runfiles = executable_runfiles.merge_all(group_runfiles),
        ),
        FuchsiaTestsManifestInfo(
            manifest = test_manifest,
        ),
    ]

_fuchsia_all_test = rule(
    implementation = _fuchsia_tests_impl,
    doc = """Captures all tests in the project.""",
    toolchains = ["@fuchsia_sdk//fuchsia:toolchain"],
    attrs = {
        "deps": attr.label_list(
            doc = "All test groups within this project.",
            providers = [FuchsiaTestGroupInfo],
        ),
        "_run_tests_tool": attr.label(
            doc = "The command used to run all test groups.",
            default = "//infra/tools:run_tests",
            executable = True,
            cfg = "target",
        ),
        "_run_test_group_tool": attr.label(
            doc = "The command used to run a test group.",
            default = "//infra/tools:run_test_group",
            executable = True,
            cfg = "target",
        ),
    },
    test = True,
)

def fuchsia_tests(*, tags = [], **kwargs):
    """See _fuchsia_all_test for argument descriptions."""

    _fuchsia_all_test(tags = tags + [
        # TODO(fxbug.dev/98996): Use ffx isolation. ffx test run currently needs
        # to access ~/.local/share/Fuchsia/ffx/ or else it crashes.
        "no-sandbox",
        "no-cache",

        # Mark test as manual so that `bazel test //...` doesn't run tests
        # multiple times.
        "manual",
    ], **kwargs)
