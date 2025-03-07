# Copyright 2022 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

"""Common utilities needed by infra rules."""

_INVALID_LABEL_CHARACTERS = "\"!%@^_#$&'()*+,;<=>?[]{|}~/".elems()

def sum(nums):
    total = 0
    for n in nums:
        total += n
    return total

def normalized_target_name(target):
    label = target.name.lower()
    for c in _INVALID_LABEL_CHARACTERS:
        label = label.replace(c, ".")
    return label

def get_project_execroot(ctx):
    # Gets the project/workspace execroot relative to the output base.
    # See https://bazel.build/docs/output_directories.
    return "execroot/%s" % ctx.workspace_name

def get_target_execroot(ctx, target):
    # Gets the execroot for a given target, relative to the project execroot.
    # See https://bazel.build/docs/output_directories.
    return target[DefaultInfo].files_to_run.runfiles_manifest.dirname + "/" + ctx.workspace_name

ASAN_ATTRS = {
    "asan_enabled": attr.bool(
        doc = "Determines whether this target's deps should be built with ASAN.",
    ),
    "hwasan_enabled": attr.bool(
        doc = "Determines whether this target's deps should be built with HWASAN.",
    ),
    "_allowlist_function_transition": attr.label(
        default = "@bazel_tools//tools/allowlists/function_transition_allowlist",
    ),
}

RELEASE_ATTRS = {
    "pkg_name": attr.string(
        mandatory = True,
        doc = "The package where the artifacts will be published to in CIPD. Example: fuchsia/drivers/backlight/debug-symbols-x64",
    ),
    "attach_sdk_version": attr.bool(
        doc = "Whether to automatically append SDK version as release tag.",
        default = True,
    ),
    "release_tags": attr.string_dict(
        doc = "Dictionary of release tags for the artifacts getting released.",
    ),
}

def collect_release_tags(ctx):
    # Collect release tags for the artifacts getting released
    tags = []
    if ctx.attr.attach_sdk_version:
        toolchain = ctx.toolchains["@rules_fuchsia//fuchsia/toolchains:sdk"]
        sdk_id = toolchain.sdk_id
        tags.append({
            "key": "version",
            "value": sdk_id,
        })

    for key, value in ctx.attr.release_tags.items():
        tags.append({
            "key": key,
            "value": value,
        })
    return tags

def _build_with_asan_transition_impl(settings, attr):
    current_features = settings["//command_line_option:features"]
    new_features = list(current_features)

    if attr.asan_enabled and "asan" not in current_features:
        new_features.append("asan")

    if attr.hwasan_enabled and "hwasan" not in current_features:
        new_features.append("hwasan")

    # Don't transition if features don't change.
    if current_features == new_features:
        return {}

    return {"//command_line_option:features": new_features}

build_with_asan_transition = transition(
    implementation = _build_with_asan_transition_impl,
    inputs = ["//command_line_option:features"],
    outputs = ["//command_line_option:features"],
)

def stub_executable(ctx):
    """Returns a stub executable that fails with a message."""
    executable_file = ctx.actions.declare_file(ctx.label.name + "_fail.sh")
    content = """#!/bin/bash
    echo "---------------------------------------------------------"
    echo "ERROR: Attempting to run a target or dependency that is not runnable"
    echo "Got {target}"
    echo "---------------------------------------------------------"
    exit 1
    """.format(target = ctx.attr.name)

    ctx.actions.write(
        output = executable_file,
        content = content,
        is_executable = True,
    )

    return executable_file

def flatten(elements):
    """Flattens an arbitrarily nested list of lists to non-list elements."""
    result = []
    unprocessed = list(elements)
    for _ in range(len(str(unprocessed))):
        if not unprocessed:
            return result
        elem = unprocessed.pop()
        if type(elem) == "list":
            unprocessed.extend(elem)
        else:
            result.append(elem)
    fail("Unable to flatten list!")

def collect_runfiles(ctx, *elements):
    """Collects multiple types of elements (...files, ...targets, ...runfiles) into runfiles."""

    # Map to runfiles objects.
    runfiles = []
    for elem in flatten(elements):
        if type(elem) == "Target":
            runfiles.append(elem[DefaultInfo].default_runfiles)
            runfiles.append(ctx.runfiles(elem[DefaultInfo].files.to_list()))
            files_to_run = elem[DefaultInfo].files_to_run
            if files_to_run.executable and files_to_run.runfiles_manifest:
                runfiles.append(ctx.runfiles([
                    files_to_run.executable,
                    files_to_run.runfiles_manifest,
                ]))
        elif type(elem) == "File":
            runfiles.append(ctx.runfiles([elem]))
        elif type(elem) == "runfiles":
            runfiles.append(elem)
        elif elem != None:
            fail("Unable to get runfiles from %s: %s" % (type(elem), str(elem)))

    # Merges runfiles for a given target.
    return ctx.runfiles().merge_all(runfiles)

def filter(obj, value = None, exclude = True):
    """Recursively removes matching fields/elements from an object by mutating."""
    if type(obj) not in ("dict", "list"):
        fail("Unsupported data type.")

    nested_fields = [obj]

    # Since dictionaries and lists can be represented as DAGs, this represents
    # one filter operation within an iterative BFS.
    def filter_next():
        obj = nested_fields.pop(0)

        # Lists and dictionaries can both be represented as key-value pairs.
        for k, nested in (obj.items() if type(obj) == "dict" else enumerate(obj)):
            if type(nested) in ("dict", "list"):
                # Add a nested object to the BFS queue.
                nested_fields.append(nested)
            elif (nested == value) == exclude:
                # Remove the matching value's field by mutating the object.
                obj.pop(k)

    # Using and iterative BFS to filter all matching values within `obj` should
    # take less than `len(str(obj))` iterations.
    for _ in range(len(str(obj))):
        # Empty nested_fields means that we're done with our BFS.
        if not nested_fields:
            return obj
        filter_next()

    # In case the previous assumption is violated.
    fail("Unable to filter all none values!")
