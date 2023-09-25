# Copyright 2023 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

"""Creates a pip repo for python dependencies needed by fuchsia_infra_bazel_rules."""

load("@rules_python//python:pip.bzl", "pip_parse")

def fuchsia_infra_deps():
    pip_parse(
        name = "fuchsia_infra_pip",
        requirements_lock = "@fuchsia_infra//infra/tools:requirements.txt",
    )
