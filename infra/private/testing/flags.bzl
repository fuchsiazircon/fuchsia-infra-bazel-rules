# Copyright 2024 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

"""Contains feature-flags which allow us to validate experimental changes atomically."""

# TODO(chandarren): Perform soft transition.
# load("//tools/orchestrate:flags.bzl", ORCHESTRATE_EXPERIMENTS = "ENABLED_EXPERIMENTS")
ORCHESTRATE_EXPERIMENTS = [
    # Ignore hardware test groups.
    "no-schedule-HW",

    # Don't use orchestrate for host test groups.
    "no-orchestrate-HOST",

    # Don't use orchestrate for emulator test groups.
    "no-orchestrate-EMU",

    # Don't use orchestrate for hardware test groups.
    "no-orchestrate-HW",

    # Controls whether the subrunner is involved with emulator provisioning.
    "subrunner-provisioning-EMU",

    # Controls whether several XDG-related environment variables are set by the
    # subrunner.
    "subrunner-xdg-setup",

    # Controls whether the subrunner sets the FFX_ISOLATE_DIR environment
    # variable.
    "subrunner-isolation-setup",

    # Controls whether the subrunner intializes an ffx repository before running
    # tests.
    "subrunner-repository-setup",

    # Controls whether the subrunner dumps ffx logs to stdout.
    "subrunner-ffx-logging",
]

# Enabled test group experiments/features.
ENABLED_EXPERIMENTS = [
    # Schedule all test groups by default.
    "schedule",

    # Run orchestrate as the entrypoint for test orchestration.
    "orchestrate",
] + ORCHESTRATE_EXPERIMENTS

def get_effective_experiments(test_target, experiments):
    """Returns a list of effective experiments for the given test_target.

    Performs the following operations from LTR:
     - Filter experiments "{foo}-$SUFFIX" that are in
        `test_target.applicable_experiment_suffixes`.
     - Treats experiment "no-{foo}" as disabling experiment "{foo}" to the left.
     - Remove duplicate experiments.
     - Sort experiments, so equality checking can be done easier.

    Example:
        Given [ "schedule-VIM3", "no-schedule-FUCHSIA", "schedule-QEMU" ],
        applied against TEST_TARGET.VIM3 ==> [],
        applied against TEST_TARGET.QEMU ==> [ "schedule" ].

    Args:
        test_target: The TestTarget to filter irrelevant experiments.
        experiments: A list of experiments.
    Returns:
        A sorted non-duplicate list of effective applicable experiments.
    """

    def split_experiment(experiment):
        parts = experiment.split("-")
        prefix = None
        suffix = None
        if parts[0] == "no":
            prefix = parts.pop(0)
        if parts[-1].upper() == parts[-1]:
            suffix = parts.pop()
        stem = "-".join(parts)
        return prefix, stem, suffix

    # Keep running set of effective experiments.
    effective_experiments = {}
    for experiment in experiments:
        prefix, stem, suffix = split_experiment(experiment)
        if suffix in test_target.applicable_experiment_suffixes:
            if prefix == "no":
                effective_experiments.pop(stem, None)
            else:
                effective_experiments[stem] = True
    return sorted(effective_experiments.keys())
