# Copyright 2022 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

"""Rule to create a cipd_upload_manifest.json file which can be used by infra to upload to CIPD.

Sample usage:
```
fuchsia_artifact_cipd_release(
    name = "artifact_cipd_release",
    deps = [
        "//src/fortune_teller:pkg",
    ],
)
```
"""

load("@bazel_skylib//lib:paths.bzl", "paths")

#TODO: make this provider public
load("@fuchsia_sdk//fuchsia/private:providers.bzl", "FuchsiaPackageInfo")
<<<<<<< PATCH SET (62e348 [cipd][local] Add support for using local CIPD)
load("//infra/private:utils.bzl", "ASAN_ATTRS", "build_with_asan_transition", "get_project_execroot")
load(":fuchsia_cipd_local_release.bzl", "fuchsia_cipd_local_release")
=======
>>>>>>> BASE      (ccc385 [roll] Roll fuchsia-infra-bazel-rules-luci_auth-cipd package)
load("//infra/private:providers.bzl", "FuchsiaCIPDManifestInfo")
load(
    "//infra/private:utils.bzl",
    "ASAN_ATTRS",
    "RELEASE_ATTRS",
    "build_with_asan_transition",
    "collect_release_tags",
    "get_project_execroot",
)

def _fuchsia_artifact_cipd_release_impl(ctx):
    outfiles = []
    file_configs = []

    cpu = None
    for dep in ctx.attr.deps:
        package = dep[FuchsiaPackageInfo]
        far_file = package.far_file
        outfiles.append(far_file)
        file_configs.append({
            "source": paths.join(get_project_execroot(ctx), far_file.path),
            "dest": package.package_name,
        })
        cpu = cpu or package.fuchsia_cpu
        if cpu != package.fuchsia_cpu:
            fail("fuchsia_cpu in all packages need to be the same.")

    for src, dest in ctx.attr.extra_content.items():
        files_list = src[DefaultInfo].files.to_list()
        if not dest.endswith("/") and len(files_list) > 1:
            fail("To map multiple files in %s, the content mapping %s should end with a slash to indicate a directory." % (ctx.label.name, dest))

        if dest.startswith("/"):
            dest = dest[1:]

        for f in files_list:
            d = dest
            if dest.endswith("/"):
                d = d + f.basename

            outfiles.append(f)
            file_configs.append({
                "source": paths.join(get_project_execroot(ctx), f.path),
                "dest": d,
            })

    cipd_manifest = ctx.actions.declare_file("%s_cipd_upload_manifest.json" % ctx.attr.name)
    ctx.actions.write(
        output = cipd_manifest,
        content = json.encode_indent({
            "pkg_name": ctx.attr.pkg_name.replace("{cpu}", cpu),
            "files": file_configs,
            "tags": collect_release_tags(ctx),
        }),
        is_executable = False,
    )

    return [
        DefaultInfo(files = depset(direct = [cipd_manifest] + outfiles)),
        FuchsiaCIPDManifestInfo(manifest = cipd_manifest),
    ]

_build_fuchsia_artifact_cipd_release_manifest = rule(
    doc = "Create a cipd_upload_manifest.json which will be used for CIPD uploading.",
    implementation = _fuchsia_artifact_cipd_release_impl,
    toolchains = ["@fuchsia_sdk//fuchsia:toolchain"],
    attrs = {
        "deps": attr.label_list(
            mandatory = True,
            allow_empty = False,
            doc = "Fuchsia package archives to upload.",
            providers = [FuchsiaPackageInfo],
            cfg = build_with_asan_transition,
        ),
        "extra_content": attr.label_keyed_string_dict(
            doc = """A map of dependencies and their destination in the CIPD package.
                     If a destination ends with a slash, it is assumed to be a directory""",
            mandatory = False,
            allow_files = True,
            cfg = build_with_asan_transition,
        ),
    } | ASAN_ATTRS | RELEASE_ATTRS,
)

def fuchsia_artifact_cipd_release(*, name, tags = ["manual"], **kwargs):
    _build_fuchsia_artifact_cipd_release_manifest(name = name, tags = tags, **kwargs)
    local_release_name = name + ".local_release"
    fuchsia_cipd_local_release (
        name = local_release_name,
        release_manifest = name
    )

