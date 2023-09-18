#!/usr/bin/python3
# Copyright 2018 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.
"""Script to format JSON files.

This script accepts a list of files as arguments, and for each of them attempts
to parse it as JSON, and update it in-place with a pretty-printed version. Stops
on the first error.
"""

import argparse


import json


import os
import sys


def main():
    parser = argparse.ArgumentParser()

    args = parser.parse_args()
    print("foo")


if __name__ == "__main__":
    main()
