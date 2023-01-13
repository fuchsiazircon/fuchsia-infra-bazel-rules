#!/bin/bash

# Copyright 2022 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

# This script redirects to the common.sh found in the sdk-integration submodule.

SDK_INTEGRATION_SIBLING="$(cd "$(dirname "$(dirname "$(dirname "$(dirname "${BASH_SOURCE[0]}")")")")" >/dev/null 2>&1 && pwd)"/sdk-integration
echo $SDK_INTEGRATION_PATH
echo $SDK_INTEGRATION_SIBLING
echo "${SDK_INTEGRATION_PATH:-$SDK_INTEGRATION_SIBLING}"
source "${SDK_INTEGRATION_PATH:-$SDK_INTEGRATION_SIBLING}"/bazel_rules_fuchsia/scripts/common.sh || exit $?
