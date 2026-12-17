#!/usr/bin/env bash
# Al Muhdil Karim <null@yuros.org>
# Build Hugo site with content, static storage, and theme synced from external repos

set -euo pipefail



verpack_release_parse_site_make() {

    tree
    work_dirs="$(pwd)"
    git clone $themes "$work_dirs/builder" && 
   
    tree
    rm -fr "$work_dirs/builder/content" "$work_dirs/builder/static" &&
    cp -fr "$work_dirs/target/marker/"* "$work_dirs/builder/" && 
    mv "$work_dirs/builder/storage" "$work_dirs/builder/static" &&
    hugo -s "$work_dirs/builder/" --config "$work_dirs/configs/main.yaml" -d "$work_dirs/website"
    cp -fr "$work_dirs/builder/static/assets/" "$work_dirs/website/" && 
    tree
}