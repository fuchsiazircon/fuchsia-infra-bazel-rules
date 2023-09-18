# Copyright 2023 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

def _clang_tidy(ctx, tool = ""):
    res = ctx.os.exec(["test", "-e", tool], raise_on_failure = False).wait()
    if res.retcode != 0:
        fail("Unable to find tool [" + tool + "].\n" +
             "Please run ./tools/shac to setup all shac check tools.")
    pass

clang_tidy = shac.check(_clang_tidy)
