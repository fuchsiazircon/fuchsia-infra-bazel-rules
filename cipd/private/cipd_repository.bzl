# Copyright 2022 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

"""CIPD repository rule and related functions."""

load(":utils.bzl", "workspace_path", "ensure_file_contains_bucket")
load("@bazel_tools//tools/build_defs/repo:utils.bzl", "workspace_and_buildfile")

# Base URL for CIPD archives.
_CIPD_URL_TEMPLATE = "https://chrome-infra-packages.appspot.com/dl/{package_path}/{os}-{arch}/+/{tag}"

_PACKAGE_OVERRIDES_FILE_NAME = "package_overrides.json"

FAILURE_TEMPLATE_MSG = """
--------- FAILED TO UPDATE cipd_repository {} ------
This failure can result from an invalid cipd reference or the lock files could be out of date.
To attempt to fix this problem run the following command:

{} ensure-file-resolve -ensure-file {}

------------------------------------------
"""

def fetch_cipd_contents(ctx, cipd_bin, ensure_file, root = "."):
    _fetch_contents_from_cipd(ctx, cipd_bin, ensure_file, root)

def _fetch_contents_from_cipd(ctx, cipd_bin, ensure_file, root):
    result = ctx.execute(
        [
            ctx.path(cipd_bin),
            "ensure",
            "-ensure-file",
            ctx.path(ensure_file),
            "-root",
            root,
            "-max-threads=0",
        ],
    )
    if result.return_code != 0:
        fail(FAILURE_TEMPLATE_MSG.format(ctx.name, ctx.path(cipd_bin), ctx.path(ensure_file)))

def _https_url(package_path, os, arch, tag):
    return _CIPD_URL_TEMPLATE.format(package_path = package_path, os = os, arch = arch, tag = tag)

def fetch_cipd_contents_from_https(repository_ctx, package_path, os, arch, tag, sha256 = "", root = "."):
    result = repository_ctx.download_and_extract(
        _https_url(package_path, os, arch, tag),
        type = "zip",
        sha256 = sha256,
        output = root,
    )

    return result.sha256

def _fetch_contents_from_cas(ctx, cipd_bin, override):
    already_cas = ctx.which("cas")
    print(already_cas)

    tmp_dir = ctx.path(ctx.os.environ["TMPDIR"]).get_child(ctx.name + "-cas")
    result = ctx.execute(
        [
            ctx.path(cipd_bin),
            "install",
            "infra/tools/luci/cas/${platform}",
            "-root",
            "{}".format(tmp_dir),
        ],
    )
    if result.return_code != 0:
        fail("faild to install cas binary: {}".format(result.stderr))


    result = ctx.execute([
        "{}".format(tmp_dir.get_child("cas")),
        "download",
        "-cas-instance",
        override["cas_instance"],
        "-digest",
        override["cas_digest"],
        "-dir",
        "."
    ])
    if result.return_code != 0:
        fail("faild to download with cas: {}".format(result.stderr))

def _check_for_overrides(ctx):
    overrides_file = ctx.path(_overrides_file(ctx))
    if not overrides_file.exists:
        return None

    overrides = json.decode(ctx.read(overrides_file))
    for override in overrides:
        if ensure_file_contains_bucket(ctx, ctx.attr.ensure_file, override["name"]):
            return override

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
        _PACKAGE_OVERRIDES_FILE_NAME
    )

def _cipd_repository_impl(ctx):
    _write_package_overrides_symlink(ctx)
    override = _check_for_overrides(ctx)
    if override:
        # buildifier: disable=print
        print("Found override for {} in {}. Fetching from CAS instead of CIPD".format(ctx.name, _PACKAGE_OVERRIDES_FILE_NAME))
        _fetch_contents_from_cas(ctx, ctx.attr.cipd_bin, override)
    else:
        fetch_cipd_contents(ctx, ctx.attr.cipd_bin, ctx.attr.ensure_file)
    workspace_and_buildfile(ctx)

cipd_repository = repository_rule(
    implementation = _cipd_repository_impl,
    attrs = {
        "ensure_file": attr.label(allow_files = True, mandatory = True),
        "cipd_bin": attr.label(mandatory = True),
        "workspace_file": attr.label(),
        "workspace_file_content": attr.string(),
        "build_file": attr.label(),
        "build_file_content": attr.string(),
        "_overrides": attr.label(allow_files = True, default = "//:{}".format(_PACKAGE_OVERRIDES_FILE_NAME)),
    },
    configure = True,
)


#NOTES:
# To get cas binary
# make temp, cipd init
# cipd install "infra/tools/luci/cas/\${platform}" -root {TMP}

# To download cas content
# cas download -cas-digest <cas-digest> -dir <the directory that the CIPD package is normally downloaded to>

# Need to run `bazel sync --confiure` after the package overrides is tracked
