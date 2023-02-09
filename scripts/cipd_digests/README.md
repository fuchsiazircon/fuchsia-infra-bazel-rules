# Copyright 2022 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

These files can be updated by calling
`cipd selfupdate-roll -version-file scripts/cipd_digests/cipd_client_version -version <NEW_VERSION>`

Until `bootstrap_cipd.sh` is migrated to the released Bazel SDK on git, care
must be taken to ensure that these versions do not diverge to prevent unexpected
behavior.
