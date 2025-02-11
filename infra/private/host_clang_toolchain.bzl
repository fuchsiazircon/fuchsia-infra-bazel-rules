# Copyright 2023 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

load("@bazel_tools//tools/build_defs/cc:action_names.bzl", "ACTION_NAMES")
load(
    "@bazel_tools//tools/cpp:lib_cc_configure.bzl",
    "escape_string",
    "get_cpu_value",
    "resolve_labels",
)
load("@bazel_tools//tools/cpp:unix_cc_configure.bzl", "configure_unix_toolchain")

_FUCHSIA_CLANG_SYMLINK_NAME = "fuchsia-clang"

def configure_fuchsia_clang_host_toolchain(name):
    """Configures a host toolchain based on a fuchsia_clang installation.

    This macro will create a host toolchain based off of a `fuchsia_clang`
    repository. The `fuchsia_clang` repository must be instantiated in your
    WORKSPACE for this to work correctly.

    Note: This only works for linux machines. For mac machines we will fall
    back to the local c++ toolchain.
    ```
    load("@rules_fuchsia//fuchsia:clang.bzl", "fuchsia_clang_repository")
    fuchsia_clang_repository(
        name = "fuchsia_clang",
        ...
    )

    configure_fuchsia_clang_host_toolchain(name="host_toolchain")
    ```

    Args:
        name: The name of the repository
    """

    # We first create the toolchain definitions held in their own repository.
    # We need to do this in a separate repository because the configure_unix_toolchain
    # method writes its own BUILD files which would prevent us from defining our
    # toolchain rules. We could put this in a sub-directory but that makes the
    # discovery harder for users since most toolchains are expected to be defined
    # in top-level build rules.
    _generate_fuchsia_clang_host_toolchain(name = name)

    # Next we create a repository which is responsible for configuring the
    # unix toolchain for us. This defers the logic to rules_cc but uses our
    # fuchsia_clang toolchain.
    _auto_configure_fuchsia_clang_host_toolchain(name = name + "_auto_conf_toolchain")

    #TODO: Should we automatically register the toolchain?
    native.register_toolchains("@{}//:all".format(name))

def _auto_configure_fuchsia_clang_host_toolchain_impl(ctx):
    paths = resolve_labels(ctx, [
        "@fuchsia_clang//:bin/clang",
        "@fuchsia_infra//infra/private/templates:wrap_clang.sh.template",
    ])

    # We need to create a symlink to fuchsia_clang instead of resolving the paths
    # directly from the repository. Doing this is important for the performance
    # of this rule. For every reference to a path in the fuchsia_clang repository,
    # this rule will be run. So if we need to reference 10 tools then this function
    # will be called 10 times. We use bin/clang as a marker, since we know it won't
    # go away, to set up the symlink so we don't have to resolve external paths
    # and we get to limit the amount of times that this function restarts.
    fuchsia_clang_path = paths["@fuchsia_clang//:bin/clang"].dirname.dirname
    ctx.symlink(fuchsia_clang_path, _FUCHSIA_CLANG_SYMLINK_NAME)

    # Create a wrapper script around clang. The reason for this wrapper is because
    # the unix_cc_configure call will `readlink -f` on whatever we pass in as
    # the "gcc" tool. The clang tool in fuchsia_clang is just a symlink to llvm
    # so resolving the link will change the name. This is a problem because llvm
    # will look at the name of the symlink to figure out what subtool to execute.
    # When we change the name from clang -> llvm we will fail to launch the
    # correct subtool. We wrap the call to clang here so that we avoid this problem.
    ctx.template(
        "wrap_clang.sh",
        paths["@fuchsia_infra//infra/private/templates:wrap_clang.sh.template"],
        {
            "{cc}": escape_string(paths["@fuchsia_clang//:bin/clang"]),
        },
    )

    cpu = get_cpu_value(ctx)

    overriden_tools = {
        "ar": _fuchsia_clang_path("bin/llvm-ar"),
        "cpp": _fuchsia_clang_path("bin/clang++"),
        "gcc": "wrap_clang.sh",
        "lld": _fuchsia_clang_path("bin/lld"),
        "objdump": _fuchsia_clang_path("bin/llvm-objdump"),
        "ld": _fuchsia_clang_path("bin/ld.lld"),
        ACTION_NAMES.strip: _fuchsia_clang_path("bin/llvm-strip"),
        "nm": _fuchsia_clang_path("bin/llvm-nm"),
        "objcopy": _fuchsia_clang_path("bin/llvm-objcopy"),
        "dwp": _not_available(),
        "compat-ld": _not_available(),
        "gcov": _not_available(),
        "gcov-tool": _not_available(),
    }

    configure_unix_toolchain(ctx, cpu, overriden_tools)

_auto_configure_fuchsia_clang_host_toolchain = repository_rule(
    implementation = _auto_configure_fuchsia_clang_host_toolchain_impl,
)

def _generate_fuchsia_clang_host_toolchain_impl(ctx):
    paths = resolve_labels(ctx, [
        "@fuchsia_infra//infra/private/templates:clang_host_toolchain.BUILD.bazel",
    ])
    ctx.file("WORKSPACE.bazel", content = "")

    if ctx.os.name == "linux":
        ctx.template(
            "BUILD.bazel",
            paths["@fuchsia_infra//infra/private/templates:clang_host_toolchain.BUILD.bazel"],
            {
                "{cpu}": get_cpu_value(ctx),
                "{name}": ctx.name,
            },
        )
    else:
        # We only support toolchains on linux. For other OSs we leave the build
        # file empty so no toolchains are registered.
        ctx.file("BUILD.bazel", content = "")

_generate_fuchsia_clang_host_toolchain = repository_rule(
    implementation = _generate_fuchsia_clang_host_toolchain_impl,
)

def _fuchsia_clang_path(p):
    """Maps a path in the fuchsia_clang symlink to the local repo"""
    return "{}/{}".format(_FUCHSIA_CLANG_SYMLINK_NAME, p)

def _not_available():
    """A placeholder path which clearly shows that a tool is not available"""
    return "/usr/bin/false"
