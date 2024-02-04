# Copyright 2023 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

"""Utility functions."""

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

def ensure_file_contains_bucket(ctx, ensure_file, bucket_name):
    """Checks to see if an ensure file references a cipd bucket

    This method will read the ensure file to get the path to the resolved
    versions file.
    The resolved versions file will then be checked for matches against the
    specified `bucket_name`.

    This method will fail if there is no $ResolvedVersions entry in the ensure
    file or if any files cannot be found.

    Any $-bracketed full path part in `bucket_name` will be syntactically
    matched against an arbitrary full path part in the resolve file. Examples:
     - fuchsia/tools/orchestrate/${foo-bar-baz} *will* match against
       fuchsia/tools/orchestrate/linux-amd64
     - fuchsia/sdk/core/fuchsia-bazel-rules/${platform/os} *is invalid*
     - fuchsia/sdk/core/fuchsia-bazel-rules/os-${platform} *is invalid*

    Args:
        ctx: A repository_ctx instance.
        ensure_file: The path to the ensure file.
        bucket_name: The CIPD bucket to check for.

    Returns:
        True if the bucket is referenced by the associated resolve file.
    """
    contents = ctx.read(ctx.path(ensure_file)).splitlines()
    resolved_file = None

    for line in contents:
        if line.startswith("$ResolvedVersions"):
            # split on spaces and ignore the first entry
            for v in line.split(" ")[1:]:
                # split(" ") will include empty entries if there are multiple
                # spaces so we need to account for this.
                if len(v) > 0:
                    resolved_file = v
                    break

    if resolved_file == None:
        fail("Cannot find a resolved file in {}".format(ensure_file))

    # Resolved files are relative to the ensure file or absolute
    if resolved_file.startswith("/"):
        # it is absolute
        resolved_path = ctx.path(resolved_file)
    else:
        # it is relative to the ensure file
        resolved_path = ctx.path(ensure_file).dirname.get_child(resolved_file)

    def _match_path(path_pattern, path):
        pattern_parts = path_pattern.split("/")
        path_parts = path.split("/")
        if len(pattern_parts) != len(path_parts):
            return False
        for pattern_part, path_part in zip(pattern_parts, path_parts):
            if pattern_part.startswith("${") and pattern_part.endswith("}"):
                continue
            if pattern_part == path_part:
                continue
            return False
        return True

    for line in ctx.read(resolved_path).splitlines():
        # do an exact match of the bucket with whitespace removed
        if _match_path(bucket_name, line.strip()):
            return True

    # no match found
    return False
