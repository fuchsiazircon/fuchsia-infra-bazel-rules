# Copyright 2023 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

def _buildifier(ctx, tool = "buildifier"):
    base_cmd = [ctx.scm.root + "/" + tool]

    bazel_files = [
        f
        for f in ctx.scm.affected_files()
        if f.endswith((".bzl", ".bazel", ".star")) or f in ["WORKSPACE", "BUILD"]
    ]
    if not bazel_files:
        return

    original_contents = {}
    procs = {}
    for filepath in bazel_files:
        original = str(ctx.io.read_file(filepath))
        original_contents[filepath] = original
        procs[filepath] = ctx.os.exec(base_cmd + ["-"], stdin = original)

    for filepath, proc in procs.items():
        res = proc.wait()
        original = original_contents[filepath]
        if res.stdout != original:
            ctx.emit.finding(
                filepath = filepath,
                level = "error",
                replacements = [res.stdout],
            )

buildifier = shac.check(_buildifier, formatter = True)
