#!/bin/bash
# Copyright 2022 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

# This script is used to output the global test manifest which can be consumed
# by infra for CI/CQ.

third_party/sdk-integration/bazel_rules_fuchsia/scripts/emit_test_manifest.sh //tests:tests
