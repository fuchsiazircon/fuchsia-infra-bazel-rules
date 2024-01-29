# Copyright 2023 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

"""Defines a second WORKSPACE rule that bootstraps go dependencies."""

load("@io_bazel_rules_go//go:deps.bzl", "go_register_toolchains", "go_rules_dependencies")
load("@com_google_protobuf//:protobuf_deps.bzl", "protobuf_deps")

def fuchsia_infra_go_deps(version = "1.20.7"):
    go_rules_dependencies()

    go_register_toolchains(version = version)

    protobuf_deps()
