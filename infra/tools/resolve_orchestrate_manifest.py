#!/usr/bin/env python3
# Copyright 2024 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

"""Resolves the product bundle within the test orchestration manifest."""

import argparse
import json
import subprocess
import tempfile
from pathlib import Path
from typing import Any, Dict, Optional


def run(*args: str, **kwargs) -> str:
    return subprocess.check_output(args, **kwargs).decode("utf-8").strip()


def resolve_pb(sdk_version: str, intermediate_manifest: Dict[str, Any]):
    def _add_transfer_manifest(test_config: Optional[Dict[str, Any]]):
        if test_config:
            ffx = test_config["ffx_path"]
            product_bundle = test_config["product_bundle"]
            transfer_url = run(
                ffx,
                "product",
                "lookup",
                product_bundle,
                sdk_version,
                "--base-url",
                f"gs://fuchsia/development/{sdk_version}",
                env={"FFX_ISOLATE_DIR": tempfile.mkdtemp()},
            )
            test_config["transfer_url"] = transfer_url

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
        "--sdk-version",
        help="The sdk version.",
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
                args.sdk_version,
                json.loads(Path(args.intermediate_manifest).read_text()),
            )
        )
    )


if __name__ == "__main__":
    main()
