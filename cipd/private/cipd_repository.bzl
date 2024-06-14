# Copyright 2022 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

"""CIPD repository rule and related functions."""

load(":utils.bzl", "ensure_file_contains_bucket", "workspace_path")
load("@bazel_tools//tools/build_defs/repo:utils.bzl", "workspace_and_buildfile")

# Base URL for CIPD archives.
_CIPD_URL_TEMPLATE = "https://chrome-infra-packages.appspot.com/dl/{package_path}/{os}-{arch}/+/{tag}"

_PACKAGE_OVERRIDES_FILE_NAME = "package_overrides.json"
_DEFAULT_CAS_INSTANCE = "projects/chromium-swarm/instances/default_instance"

FAILURE_TEMPLATE_MSG = """
--------- FAILED TO UPDATE cipd_repository {} ------
This failure can result from an invalid cipd reference or the lock files could be out of date.
To attempt to fix this problem run the following command:

{} ensure-file-resolve -ensure-file {}

------------------------------------------
"""

def fetch_cipd_contents(ctx, cipd_bin, ensure_file, output_dir = "."):
    _fetch_contents_from_cipd(ctx, cipd_bin, ensure_file, output_dir)

def _fetch_contents_from_cipd(ctx, cipd_bin, ensure_file, output_dir):
    result = ctx.execute(
        [
            ctx.path(cipd_bin),
            "ensure",
            "-ensure-file",
            ctx.path(ensure_file),
            "-root",
            output_dir,
            "-max-threads=0",
        ],
    )
    if result.return_code != 0:
        fail(FAILURE_TEMPLATE_MSG.format(ctx.name, ctx.path(cipd_bin), ctx.path(ensure_file)))

def _https_url(package_path, os, arch, tag):
    return _CIPD_URL_TEMPLATE.format(package_path = package_path, os = os, arch = arch, tag = tag)

def fetch_cipd_contents_from_https(repository_ctx, package_path, os, arch, tag, sha256 = "", output_dir = "."):
    result = repository_ctx.download_and_extract(
        _https_url(package_path, os, arch, tag),
        type = "zip",
        sha256 = sha256,
        output = output_dir,
    )

    return result.sha256

def _get_cas_instance(ctx, cipd_bin):
    cas = ctx.which("cas")
    if cas:
        return "{}".format(cas)

    result = ctx.execute(
        [
            ctx.path(cipd_bin),
            "install",
            "infra/tools/luci/cas/${platform}",
            "-root",
            ".cas",
        ],
    )
    if result.return_code != 0:
        fail("failed to install cas binary: {}".format(result.stderr))

    return ".cas/cas"

def _fetch_contents_from_cas(ctx, cipd_bin, override, output_dir = "."):
    cas = _get_cas_instance(ctx, cipd_bin)

    result = ctx.execute([
        cas,
        "download",
        "-cas-instance",
        override["cas_instance"],
        "-digest",
        override["cas_digest"],
        "-dir",
        output_dir,
    ])
    if result.return_code != 0:
        fail("failed to download with cas: {}".format(result.stderr))

def _check_for_overrides(ctx):
    overrides_file = ctx.path(_overrides_file(ctx))
    if not overrides_file.exists:
        return None

    overrides = json.decode(ctx.read(overrides_file))
    if type(overrides) == "dict":
        # package_overrides.json currently take a dictionary with the key as the
        # name and the value as the digest. Continue to suppor this until we have
        # come up with a new format.
        for name in overrides.keys():
            if ensure_file_contains_bucket(ctx, ctx.attr.ensure_file, name):
                return {
                    "cas_instance": _DEFAULT_CAS_INSTANCE,
                    "cas_digest": overrides[name],
                }
    elif type(overrides) == "list":
        for override in overrides:
            if ensure_file_contains_bucket(ctx, ctx.attr.ensure_file, override["name"]):
                return override
    else:
        fail("Invalid package_overrides.json format")

    return None

def _overrides_file(ctx):
    return workspace_path(ctx, _PACKAGE_OVERRIDES_FILE_NAME)

def _write_package_overrides_symlink(ctx):
    overrides_path = _overrides_file(ctx)

    # Create a symlink to watch for changes. Note, if this file does not exist
    # the symlink will still get created but they repository rule will not run
    # if the file is added. Users will need to run `bazel sync --configure` to
    # pick up the change.
    ctx.symlink(
        overrides_path,
        _PACKAGE_OVERRIDES_FILE_NAME,
    )

def _cipd_repository_impl(ctx):
    _write_package_overrides_symlink(ctx)
    override = _check_for_overrides(ctx)
    if override:
        # buildifier: disable=print
        print("Found override for {} in {}. Fetching from CAS instead of CIPD".format(ctx.name, _PACKAGE_OVERRIDES_FILE_NAME))
        _fetch_contents_from_cas(ctx, ctx.attr.cipd_bin, override, ctx.attr.content_root)
    else:
        fetch_cipd_contents(ctx, ctx.attr.cipd_bin, ctx.attr.ensure_file, ctx.attr.content_root)
    workspace_and_buildfile(ctx)

cipd_repository = repository_rule(
    implementation = _cipd_repository_impl,
    doc = """A repository rule which can download contents from cipd.

    This rule will take a cipd ensure file and a cipd binary and will make the
    contents of the cipd bucket available as a repository.

    ```
    load("@bazel_tools//tools/build_defs/repo:http.bzl", "http_archive")

    cipd_tool_repository(
        name = "cipd_tool",
    )

    cipd_repository(
        name = "fuchsia_sdk",
        cipd_bin = "@cipd_tool//:cipd",
        ensure_file = "//manifests:bazel_sdk.ensure",
    )
    ```

    An ensure file should look similar to the following and must include a
    $ResolvedVersions entry.
    ```
    $ResolvedVersions bazel_sdk.resolved
    $VerifiedPlatform linux-amd64 mac-amd64
    fuchsia/sdk/core/fuchsia-bazel-rules/${os=linux}-${arch} version:13.20230710.1.1
    fuchsia/sdk/core/fuchsia-bazel-rules/${os=mac}-amd64 version:13.20230710.1.1`
    ```

    A user can override a cipd_repository with a package_overrides.json file that
    sits at the root of the repository. This override will allow the user to
    replace the contents with something in a different storage mechansism like CAS.
    This functionality is mainly used in infrastructure. The overrides file will
    take the shape like the following:
    ```
    [
	    {
		"name": "fuchsia/sdk/core/fuchsia-bazel-rules/linux-amd64",
		"src":  "cipd",
		"override_with": "cas",
		"cas_digest": <CAS_DIGEST>,
		"cas_instance": <CAS_INSTANCE>
	    }
    ]
    ```

    If this file is added after an initial build, you must call `bazel sync --configure`
    to start tracking the overrides file.
    """,
    attrs = {
        "ensure_file": attr.label(allow_files = True, mandatory = True),
        "cipd_bin": attr.label(mandatory = True),
        "workspace_file": attr.label(),
        "workspace_file_content": attr.string(),
        "build_file": attr.label(),
        "build_file_content": attr.string(),
        "content_root": attr.string(
            doc = """The base directory to place fetched artifacts, relative to the new repository's root.
            `build_file[_content]` and `workspace_file[_content]` are unaffected by this field and always placed at the new repository's root.""",
            default = ".",
        ),
        "_overrides": attr.label(allow_files = True, default = "//:{}".format(_PACKAGE_OVERRIDES_FILE_NAME)),
    },
    # This is needed to allow users to pick up package_override.json files when
    # they call bazel sync --configure
    configure = True,
)
