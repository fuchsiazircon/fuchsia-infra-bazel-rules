# Copyright 2023 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

def _clang_format(ctx, tool = "clang-format"):
    base_cmd = [ctx.scm.root + "/" + tool]

    cc_files = [
        f
        for f in ctx.scm.affected_files()
        if f.endswith((".c", ".cc", ".cpp", ".h"))
    ]
    if not cc_files:
        return

    original_contents = {}
    procs = {}
    for filepath in cc_files:
        original = str(ctx.io.read_file(filepath))
        original_contents[filepath] = original
        procs[filepath] = ctx.os.exec(base_cmd + [filepath])

    for filepath, proc in procs.items():
        res = proc.wait()
        original = original_contents[filepath]
        if res.stdout != original:
            ctx.emit.finding(
                filepath = filepath,
                level = "error",
                replacements = [res.stdout],
            )

clang_format = shac.check(_clang_format, formatter = True)
