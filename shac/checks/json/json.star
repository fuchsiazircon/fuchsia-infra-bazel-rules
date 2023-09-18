# Copyright 2023 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

def json_formatter(tool):
    def _json_formatter(ctx):
        res = ctx.os.exec(["test", "-e", tool], raise_on_failure = False).wait()
        if res.retcode != 0:
            fail("Unable to find tool [" + tool + "].\n" +
                 "Please run ./tools/shac to setup all shac check tools.")
        pass

    return shac.check(_json_formatter, formatter=True)
