#!/bin/bash

# Copyright 2022 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

# This script is used to generate test manifests for CI/CQ runs in the
# fuchsia-infra-bazel-rules repository only.
# Please use ./infra/scripts/emit_test_manifest.sh to add CI/CQ support for your
# own repository.

SANITIZE_MANIFEST_TOOL=//infra/tools:sanitize_manifest infra/scripts/emit_test_manifest.sh //tests
