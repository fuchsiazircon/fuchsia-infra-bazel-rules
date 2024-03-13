#!/usr/bin/env python3
# Copyright 2024 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

"""Resolves the product bundle within the test orchestration manifest."""

import argparse
import json
import re
import subprocess
import tempfile
from pathlib import Path
from typing import Any, Dict, Optional


def run(*args: str, **kwargs) -> str:
    return (
        subprocess.check_output(
            args,
            **kwargs,
            env={"FFX_ISOLATE_DIR": tempfile.mkdtemp()},
        )
        .decode("utf-8")
        .strip()
    )


def read_cipd_versions(resolve_file: str) -> list[str]:
    return [
        line.strip().split(":", 1)[1]
        for line in Path(resolve_file).read_text().strip().splitlines()
        if line.strip().startswith("version:")
    ]


def is_valid_sdk_version(ffx: str, sdk_version: str) -> list[str]:
    """Determines whether there's product bundles associated with a given sdk version."""
    product_bundles = run(ffx, "product", "list", "--version", sdk_version).splitlines()
    return len([pb for pb in product_bundles if not re.search(r"\s", pb)]) > 0


def determine_transfer_url(
    ffx: str,
    product_bundle: str,
    toolchain_sdk_version: str,
    fallback_sdk_versions: list[str],
) -> str:
    """Resolves the transfer url for a product bundle, given several sdk versions to try.

    An sdk version for e2e test invocations (that override the bazel sdk) won't
    have any associated product bundles, so we try several fallback sdk versions.
    """
    effective_sdk_version = None
    sdk_versions_to_try = [toolchain_sdk_version] + fallback_sdk_versions
    for version in sdk_versions_to_try:
        if is_valid_sdk_version(ffx, version):
            effective_sdk_version = version
            break
    if effective_sdk_version is None:
        raise f"Unable to find a usable sdk version: {sdk_versions_to_try}"
    elif effective_sdk_version != toolchain_sdk_version:
        print(
            f"""WARN: Resolving {product_bundle} with {effective_sdk_version} instead of {toolchain_sdk_version}.
This may lead to incompatibility and inadequate testing across the platform<=>product boundary.
See b/324151081."""
        )
    transfer_url = run(
        ffx,
        "product",
        "lookup",
        product_bundle,
        effective_sdk_version,
        "--base-url",
        f"gs://fuchsia/development/{effective_sdk_version}",
    )
    return transfer_url


def resolve_pb(
    intermediate_manifest: Dict[str, Any],
    toolchain_sdk_version: str,
    fallback_sdk_versions: list[str],
) -> Dict[str, Any]:
    def _add_transfer_manifest(test_config: Optional[Dict[str, Any]]) -> None:
        if test_config and test_config.get("product_bundle", None):
            test_config["transfer_url"] = determine_transfer_url(
                test_config["ffx_path"],
                test_config["product_bundle"],
                toolchain_sdk_version,
                fallback_sdk_versions,
            )

    _add_transfer_manifest(intermediate_manifest.get("hardware", None))
    _add_transfer_manifest(intermediate_manifest.get("emulator", None))
    return intermediate_manifest


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--intermediate-manifest",
        help="A path to the intermediate test orchestration manifest.",
        required=True,
    )
    parser.add_argument(
        "--toolchain-sdk-version",
        help="The sdk version used by the build toolchain.",
        required=True,
    )
    parser.add_argument(
        "--fallback-sdk-versions",
        help="A path to a cipd resolve file containing version tags for fallback sdk versions.",
        required=True,
    )
    parser.add_argument(
        "--output",
        help="Where to write the resulting test orchestration manifest.",
        required=True,
    )

    args = parser.parse_args()

    Path(args.output).write_text(
        json.dumps(
            resolve_pb(
                json.loads(Path(args.intermediate_manifest).read_text()),
                args.toolchain_sdk_version,
                # TODO(b/324151081): These may be incompatible and inadequate
                # across the platform <=> product boundary. Figure out how to
                # build and retrieve companion images during Bazel SDK LSCs.
                read_cipd_versions(args.fallback_sdk_versions),
            )
        )
    )


if __name__ == "__main__":
    main()
