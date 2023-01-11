#!/bin/bash

# Copyright 2022 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

# This script redirects to the common.sh found in the sdk-integration submodule.

source "$(cd "$(dirname "$(dirname "${BASH_SOURCE[0]}")")" >/dev/null 2>&1 && pwd)"/third_party/sdk-integration/bazel_rules_fuchsia/scripts/common.sh || exit $?
