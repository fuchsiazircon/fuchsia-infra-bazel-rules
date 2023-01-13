#!/bin/bash

# Copyright 2022 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

# This script is used to generate test manifests for CI/CQ runs in the
# fuchsia-infra-bazel-rules repository only.
# Please use ./infra/scripts/emit_test_manifest.sh to add CI/CQ support for your
# own repository.

export SDK_INTEGRATION_PATH="$(cd "$(dirname "$(dirname "${BASH_SOURCE[0]}")")" >/dev/null 2>&1 && pwd)"/third_party/sdk-integration
export SANITIZE_MANIFEST_TOOL=//infra/tools:sanitize_manifest

function cleanup {
    unset SANITIZE_MANIFEST_TOOL
    unset SDK_INTEGRATION_PATH
}
trap cleanup EXIT

infra/scripts/emit_test_manifest.sh //tests
