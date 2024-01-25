# Copyright 2024 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

"""Contains feature-flags which allow us to validate experimental changes atomically."""

load("//infra/tools/orchestrate:flags.bzl", ORCHESTRATE_EXPERIMENTS = "ENABLED_EXPERIMENTS")

# Enabled test group experiments/features.
#
# These experiments are configured as "negative experiments" to make it easier
# to rollback experiments on individual test group targets.
ENABLED_EXPERIMENTS = [
    # TODO(b/315215669): Remove once we can flash on vim3s.
    # "no-schedule-vim3",
] + ORCHESTRATE_EXPERIMENTS
