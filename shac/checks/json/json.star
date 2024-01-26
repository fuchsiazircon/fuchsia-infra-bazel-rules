# Copyright 2023 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

def _json_formatter(ctx, tool = "json-formatter"):
    pass

json_formatter = shac.check(_json_formatter, formatter = True)
