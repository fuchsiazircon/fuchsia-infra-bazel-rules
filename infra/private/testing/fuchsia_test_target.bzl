# Copyright 2023 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

"""Defines FUCHSIA_TEST_TARGET and related helper objects."""

VALID_FUCHSIA_TEST_TARGETS = [
    "HOST",
    "QEMU",
    "VIM3",
    "SHERLOCK",
    "NELSON",
]

# Place `VALID_FUCHSIA_TEST_TARGETS` in a convenient struct for users to reference.
FUCHSIA_TEST_TARGET = struct(**{
    TEST_TARGET: TEST_TARGET
    for TEST_TARGET in VALID_FUCHSIA_TEST_TARGETS
})

# Maps FUCHSIA_TEST_TARGET to their swarming `device_type`.
_TEST_TARGET_TO_SWARMING_DEVICE_TYPE = {
    FUCHSIA_TEST_TARGET.VIM3: "Vim3",
    FUCHSIA_TEST_TARGET.SHERLOCK: "Sherlock",
    FUCHSIA_TEST_TARGET.NELSON: "Nelson",
}

# Keys are possible values `fuchsia_toolchain_info.exec_cpu`.
# Values are possible values for `FuchsiaPackageInfo.fuchsia_cpu`.
_FUCHSIA_CPUS = struct(
    x64 = "x86_64",
    arm64 = "arm64",
)

# Maps FUCHSIA_TEST_TARGET to the proper CPU architecture.
_FUCHSIA_CPU_FOR_TEST_TARGET = {
    FUCHSIA_TEST_TARGET.VIM3: _FUCHSIA_CPUS.arm64,
    FUCHSIA_TEST_TARGET.SHERLOCK: _FUCHSIA_CPUS.arm64,
    FUCHSIA_TEST_TARGET.NELSON: _FUCHSIA_CPUS.arm64,
}

# Instantiates a TestTarget.
def TestTarget(ctx, test_target):
    """Creates a new TestTarget struct.

    Args:
        ctx: A rule ctx, needed to determine fuchsia_cpu for emulators.
        test_target: A member of FUCHSIA_TEST_TARGET. Valid members are in
            `VALID_FUCHSIA_TEST_TARGETS`.
    Returns:
        A new TestTarget struct.
    """
    if not test_target in VALID_FUCHSIA_TEST_TARGETS:
        fail("Invalid device type. Valid options: " + ", ".join([
            "FUCHSIA_TEST_TARGET." + TEST_TARGET
            for TEST_TARGET in VALID_FUCHSIA_TEST_TARGETS
        ]))

    sdk = ctx and ctx.toolchains["@rules_fuchsia//fuchsia/toolchains:sdk"]
    exec_cpu = sdk.exec_cpu if sdk else "unknown"

    key = "FUCHSIA_TEST_TARGET." + test_target
    name = test_target.lower()
    is_host = test_target == FUCHSIA_TEST_TARGET.HOST
    is_fuchsia = not is_host
    is_emulator = test_target == FUCHSIA_TEST_TARGET.QEMU
    is_hardware = is_fuchsia and not is_emulator
    device_type = _TEST_TARGET_TO_SWARMING_DEVICE_TYPE.get(test_target, None)

    applicable_experiment_suffixes = [None]
    if is_fuchsia:
        applicable_experiment_suffixes.append("FUCHSIA")
    if is_emulator:
        applicable_experiment_suffixes.append("EMU")
    if is_hardware:
        applicable_experiment_suffixes.append("HW")
    applicable_experiment_suffixes.append(test_target)

    # cpu is None if not applicable, or "unknown" if we aren't able to get `sdk.exec_cpu`.
    fuchsia_cpu = getattr(_FUCHSIA_CPUS, exec_cpu, exec_cpu) if is_emulator else _FUCHSIA_CPU_FOR_TEST_TARGET.get(test_target, "unknown")
    return struct(
        key = key,
        name = name,
        test_target = test_target,
        is_host = is_host,
        is_fuchsia = is_fuchsia,
        is_emulator = is_emulator,
        is_hardware = is_hardware,
        device_type = device_type,
        fuchsia_cpu = fuchsia_cpu,
        applicable_experiment_suffixes = applicable_experiment_suffixes,
    )
