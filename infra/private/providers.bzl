# Copyright 2022 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

FuchsiaTestsManifestInfo = provider(
    doc = "A provider which provides details about the tests manifest location.",
    fields = {
        "manifest": "The test manifest",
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

FuchsiaBuilderGroupInfo = provider(
    "A provider which provides the path to the manifest from the fuchsia_build_group rule",
    fields = {
        "manifest": "The path to the manifest",
    },
)

FuchsiaTestGroupInfo = provider(
    doc = "A provider which provides information needed to set up a test group's environment and test details.",
    fields = {
        "name": "A unique name to uniquely identify this test group.",
        "exec_cpu": "The exec platform cpu to run tests (similar to host).",
        "fuchsia_cpu": "The fuchsia device cpu to run tests (i.e. target cpu).",
        "product_bundle": "The target fuchsia device's product bundle.",
        "runfiles": "The total runfiles required by this test group.",
        "test_target": "The TestTarget for the test group.",
        "tests": "A list of test properties, including execution details and cpu.",
        "experiments": "A list of experiments to enable for this test group.",
        "orchestrate_manifest": "The orchestration manifest file associated with this test group.",
        "subrunner_manifest": "The orchestration subrunner manifest file associated with this test group.",
    },
)
