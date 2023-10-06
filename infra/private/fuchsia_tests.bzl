# Copyright 2022 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

"""Project-wide testing build rules."""

load("@fuchsia_infra_workspace//:workspace_info.bzl", "WORKSPACE_OUTPUT_BASE")

#TODO: Make this not private
load("@fuchsia_sdk//fuchsia/private:providers.bzl", "FuchsiaRunnableInfo")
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

def _build_with_asan_transition_impl(settings, attr):
    if attr.asan_enabled == False:
        # no-op transition
        return {}

    current_features = settings["//command_line_option:features"]
    if not "asan" in current_features:
        current_features.append("asan")

    return {"//command_line_option:features": current_features}

build_with_asan_transition = transition(
    implementation = _build_with_asan_transition_impl,
    inputs = ["//command_line_option:features"],
    outputs = ["//command_line_option:features"],
)

def _fuchsia_group_test_impl(ctx):
    sdk = ctx.toolchains["@fuchsia_sdk//fuchsia:toolchain"]
    if (not ctx.attr.device_type) != (not ctx.attr.product_bundle):
        fail("device_type and product_bundle must be specified together.")
    tests = []
    for dep in ctx.attr.deps:
        if FuchsiaRunnableInfo in dep and not dep[FuchsiaRunnableInfo].is_test:
            fail("%s is not a test" % dep)
        tests.append(struct(
            name = str(dep.label),
            executable = dep[DefaultInfo].files_to_run.executable,
            execroot = get_target_execroot(ctx, dep),
        ))
    runfiles = [
        sdk.ffx,
        sdk.sdk_manifest,
        ctx.attr.deps,
        ctx.files.collect_extra_runfiles,
    ]
    if "emu" in ctx.attr.device_type:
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
            device_type = ctx.attr.device_type or None,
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
            doc = "Specify a physical device to run the product bundle. Defaults to qemu if a product bundle is specified.",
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
        "collect_extra_runfiles": attr.label_list(
            allow_files = True,
        ),
        "_allowlist_function_transition": attr.label(
            default = "@bazel_tools//tools/allowlists/function_transition_allowlist",
        ),
    },
    test = True,
)

def fuchsia_test_group(*, name, device_type = None, product_bundle = None, tags = [], **kwargs):
    # If a product bundle is specified, default the target device to qemu.
    if product_bundle and not device_type:
        device_type = "qemu"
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
                groups[0].device_type or "host",
                groups[0].product_bundle or "host",
            ),
        )
        manifest2 = ctx.actions.declare_file(
            "run_%s_%s_%s_%s.sh" % (
                ctx.attr.name,
                groups[0].exec_cpu,
                groups[0].device_type or "host",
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
                ctx.executable._luci_auth_tool,
                ctx.executable._run_test_group_tool,
                manifest,
                manifest2,
            ),
            manifest = manifest,
            manifest2 = manifest2,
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
                ctx.executable._luci_auth_tool.path,
                "context",
                "-scopes",
                "https://www.googleapis.com/auth/cloud-platform%20https://www.googleapis.com/auth/userinfo.email",
                "--",
                ctx.executable._run_test_group_tool.path,
                "run",
                "-input=" + group.manifest.path,
                "--",
                group.manifest2.path,
                # "--manifest",
                # group.manifest.path,
            ],
            # TODO(https://fxbug.dev/106472): Don't hard code.
            "timeout_secs": 3600,
        } for group in test_groups],
    })))

    # Write each test group's manifest.
    sdk = ctx.toolchains["@fuchsia_sdk//fuchsia:toolchain"]
    for group in test_groups:
        ctx.actions.write(group.manifest, json.encode_indent(filter({
            "transfer_url": "gs://fuchsia-public-artifacts-release/builds/8767978310682048609/transfer.json",
            "package_archives": [],
            "build_ids": [],
            "ffx_path": sdk.ffx.path,
            "cipd": {
                "openssh-portable": "fuchsia/third_party/openssh-portable/linux-amd64:latest",
            },
            # "ffx": group.product_bundle and sdk.ffx.path,
            # "product_bundle": group.product_bundle,
            # "device_type": group.device_type,
            # "tests": [{
            #     "name": test.name,
            #     "executable": test.executable.short_path,
            #     "execroot": test.execroot,
            #     # TODO(https://fxbug.dev/106472): Don't hard code.
            #     "timeout_secs": 600,
            # } for test in group.tests],
        })))

        ctx.actions.write(group.manifest2, """#!/usr/bin/env bash
pwd
""" + "\n".join([
            "echo '%s' && echo 'cd %s && %s'\n$(cd %s && %s)" % (test.name, test.execroot, test.executable.short_path, test.execroot, test.executable.short_path)
            for test in group.tests
        ]), is_executable = True)

    # Return all manifests.
    return test_manifest

def _scheduling_dimensions(group):
    if True:
        return {
            "kvm": "1",
            "device_type": "Vim3",
            "fastboot_enabled": "1",
        }
    dims = {
        "cpu": group.exec_cpu,
    }

    # TODO(fxbug.dev/106189): Support running tests on Mac, not just Linux.
    if not group.device_type:
        dims.update({
            "os": "Linux",
        })
    elif "emu" in group.device_type:
        dims.update({
            "kvm": "1",
            "os": "Linux",
        })
    else:
        dims.update({
            "device_type": group.device_type,
        })
    return dims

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
            default = "//infra/tools:ftxrunner",
            allow_single_file = True,
            executable = True,
            cfg = "target",
        ),
        "_luci_auth_tool": attr.label(
            default = "//infra/tools:luci-auth",
            allow_single_file = True,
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
