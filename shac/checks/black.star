# Copyright 2023 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

def black(tool):
    def _black(ctx):
        res = ctx.os.exec(["test", "-e", tool], raise_on_failure = False).wait()
        if res.retcode != 0:
            fail("Unable to find tool [" + tool + "].\n" +
                 "Please run ./tools/shac to setup all shac check tools.")

        base_cmd = [ctx.scm.root + "/" + tool, "--quiet"]

        py_files = [
            f
            for f in ctx.scm.affected_files()
            if f.endswith(".py") or f.endswith(".pyi")
        ]

        for filepath in py_files:
            original = ctx.io.read_file(filepath)
            temp = ctx.io.tempfile(content = original)
            res = ctx.os.exec(base_cmd + [temp]).wait()
            formatted = ctx.io.read_file(temp)
            if original != formatted:
                ctx.emit.finding(
                    filepath = filepath,
                    level = "error",
                    replacements = [str(formatted)],
                )

    return shac.check(_black, formatter = True)
