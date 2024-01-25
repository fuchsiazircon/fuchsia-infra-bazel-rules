# Copyright 2024 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

load(
    "//infra/workspace:deps.bzl",
    _fuchsia_infra_go_deps = "fuchsia_infra_go_deps",
)

# This rule should only be called after fuchsia_infra_workspace.
fuchsia_infra_go_deps = _fuchsia_infra_go_deps
