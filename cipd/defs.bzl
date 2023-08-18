# Copyright 2022 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

"""CIPD related definitions."""

load(
    "//cipd/private:cipd_tool.bzl",
    _cipd_tool_ext = "cipd_tool_ext",
    _cipd_tool_repository = "cipd_tool_repository",
)
load(
    "//cipd/private:cipd_repository.bzl",
    _cipd_repository = "cipd_repository",
    _fetch_cipd_contents = "fetch_cipd_contents",
    _fetch_cipd_contents_from_https = "fetch_cipd_contents_from_https",
)
load("@bazel_tools//tools/cpp:unix_cc_configure.bzl", "configure_unix_toolchain", "find_cc")
load(
    "@bazel_tools//tools/cpp:lib_cc_configure.bzl",
    "get_cpu_value",
    "resolve_labels",
)
load("@bazel_tools//tools/build_defs/cc:action_names.bzl", "ACTION_NAMES")

cipd_repository = _cipd_repository
cipd_tool_ext = _cipd_tool_ext
cipd_tool_repository = _cipd_tool_repository
fetch_cipd_contents = _fetch_cipd_contents
fetch_cipd_contents_from_https = _fetch_cipd_contents_from_https
