# Copyright 2023 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

"""Helper functions for shac check definitions."""

# Custom Data Provider, used for describing shac checks
# between the various rules defined in this file.
ShacCheckProvider = provider(
    fields = [
        "name",
        "tool_path",
        "register_block",
    ],
)

# ============================

def _shac_check_impl(ctx):
    lbl = ctx.attr.check.label
    check_path = "{workspace}//{package}/{filename}".format(
        workspace = lbl.workspace_root,
        package = lbl.package,
        filename = lbl.name,
    )

    symlink = ctx.actions.declare_file("tools/" + ctx.label.name + "/" + ctx.label.name)
    ctx.actions.symlink(output = symlink, is_executable = True, target_file = ctx.executable.tool)

    return [ShacCheckProvider(
        name = ctx.attr.name,
        tool_path = (ctx.attr.name, ctx.executable.tool.path),
        register_block = (check_path, ctx.attr.name),
    ), DefaultInfo(
        executable = symlink,
        files = depset([symlink]),
        runfiles = ctx.runfiles(files = [symlink]),
    )]

shac_check = rule(
    implementation = _shac_check_impl,
    attrs = {
        "check": attr.label(
            allow_single_file = True,
        ),
        "tool": attr.label(
            executable = True,
            cfg = "exec",
            allow_single_file = True,
        ),
    },
    executable = True,
)

# ============================

# TODO(b/301136767): Don't assume these shared shac checks are always located at
# //third_party/fuchsia-infra-bazel-rules/shac/...
fuchsia_infra_path = "third_party/fuchsia-infra-bazel-rules/shac"

def _configure_checks_impl(ctx):
    # Run the setup script for all checks
    # Note: this only works when this target is called using "bazel run".
    copy_script = ctx.actions.declare_file("tools/" + ctx.label.name + "_copy_to_root")
    script = """#!/bin/bash
    mkdir -p "$BUILD_WORKSPACE_DIRECTORY"/{fuchsia_infra_path}/tools/vendor

    """.format(fuchsia_infra_path = fuchsia_infra_path)

    symlinks = []
    for check in ctx.attr.checks:
        script += """
        cp "$BUILD_WORKSPACE_DIRECTORY"/{symlink} "$BUILD_WORKSPACE_DIRECTORY"/{fuchsia_infra_path}/tools/vendor/{tool};
        chmod 0777 "$BUILD_WORKSPACE_DIRECTORY"/{fuchsia_infra_path}/tools/vendor/{tool};

        """.format(
            symlink = check[DefaultInfo].files_to_run.executable.path,
            fuchsia_infra_path = fuchsia_infra_path,
            tool = check[ShacCheckProvider].name,
        )
        symlinks += [check[DefaultInfo].files_to_run.executable]
    ctx.actions.write(
        output = copy_script,
        content = script,
        is_executable = True,
    )

    return [DefaultInfo(
        executable = copy_script,
        files = depset(symlinks),
        runfiles = ctx.runfiles(files = []),
    )]

configure_checks = rule(
    implementation = _configure_checks_impl,
    attrs = {
        "checks": attr.label_list(
            providers = [DefaultInfo, ShacCheckProvider],
        ),
        "vendor_directory": attr.string(),
    },
    executable = True,
)
