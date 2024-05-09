# Copyright 2022 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

"""@fuchsia_infra private providers."""

FuchsiaBuilderGroupInfo = provider(
    "A provider which provides the path to the manifest from the fuchsia_build_group rule",
    fields = {
        "manifest": "The path to the manifest",
        "testing_manifest": "The global testing manifest capturing all the test groups in the build group.",
    },
)

FuchsiaCIPDManifestInfo = provider(
    doc = "A provider which provides details about the cipd manifest location.",
    fields = {
        "manifest": "The cipd manifest",
    },
)

FuchsiaCIPDReleaseInfo = provider(
    doc = "A provider which provides all manifests related to cipd releasing.",
    fields = {
        "manifests": "The cipd manifests",
    },
)

FuchsiaTestEnvironmentInfo = provider(
    doc = "A provider which serves as the primary key for determining which tests need to run in the same execution environment.",
    fields = {
        "exec_cpu": "The exec platform cpu to run tests (similar to host).",
        "test_target": "The TestTarget for the test group.",
        "product_bundle": "The target fuchsia device's FuchsiaProductBundleInfo.",
        "experiments": "A list of experiments to enable for this test group.",
    },
)

FuchsiaTestGroupInfo = provider(
    doc = "A provider which provides information needed to set up a test group's environment and test details.",
    fields = {
        "name": "A unique name to uniquely identify this test group.",
        "environment": "A FuchsiaTestEnvironmentInfo instance.",
        "runfiles": "The total runfiles required by this test group.",
        "environment_setup": "A list of actions needed to setup the test environment, identical in structure to `tests`. " +
                             "These are only run once for all tests in the test group.",
        "timeout_secs": "The timeout specified in seconds for this test group's actions; includes provisioning, environment setup, and testing.",
        "tests": "A list of test properties, including execution details and cpu.",
        "orchestrate_manifest": "The orchestration manifest file associated with this test group.",
        "subrunner_manifest": "The orchestration subrunner manifest file associated with this test group.",
    },
)
