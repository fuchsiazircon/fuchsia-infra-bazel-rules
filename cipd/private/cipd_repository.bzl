# Copyright 2022 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

"""CIPD repository rule and related functions."""

load(":cipd_tool.bzl", "cipd_tool_repository")
load("@bazel_tools//tools/build_defs/repo:utils.bzl", "maybe", "workspace_and_buildfile")

# Base URL for CIPD archives.
_CIPD_URL_TEMPLATE = "https://chrome-infra-packages.appspot.com/dl/{package_path}/{os}-{arch}/+/{tag}"

FAILURE_TEMPLATE_MSG = """
--------- FAILED TO UPDATE cipd_repository {} ------
This failure can result from an invalid cipd reference or the lock files could be out of date.
To attempt to fix this problem run the following command:

bazel run {} -- ensure-file-resolve -ensure-file {}

------------------------------------------
"""

def workspace_path(repo_ctx, local_path):
    """Resolve a local path relative to the main workspace directory.

    Args:
      repo_ctx: A repository_ctx instance.

      local_path: Either a Path object, or a relative or absolute path string.
          If absolute, the path is  returned as is. If relative, it is resolved
          relative to the main workspace's directory.

    Returns:
      An absolute path string.
    """
    local_path = str(local_path)
    if local_path.startswith("/"):
        return local_path

    workspace_root = repo_ctx.workspace_root
    return "%s/%s" % (workspace_root, local_path)

def fetch_cipd_contents(ctx, cipd_bin, ensure_file, root = "."):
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
        fail(FAILURE_TEMPLATE_MSG.format(ctx.name, cipd_bin, ctx.path(ensure_file)))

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

def _cipd_repository_impl(repository_ctx):
    fetch_cipd_contents(repository_ctx, repository_ctx.attr.cipd_bin, repository_ctx.attr.ensure_file)
    workspace_and_buildfile(repository_ctx)

cipd_repository = repository_rule(
    implementation = _cipd_repository_impl,
    attrs = {
        "ensure_file": attr.label(allow_files = True, mandatory = True),
        "cipd_bin": attr.label(mandatory = True),
        "workspace_file": attr.label(),
        "workspace_file_content": attr.string(),
        "build_file": attr.label(),
        "build_file_content": attr.string(),
    },
)
