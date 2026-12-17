#!/usr/bin/env bash
# Al Muhdil Karim <null@yuros.org>
# Build Hugo site with content, static storage, and theme synced from external repos

set -euo pipefail



verpack_release_parse_site_make() {

    tree
    work_dirs="$(pwd)"
    git clone $themes "$work_dirs/builder" && 
   
    tree
    mv -f "$work_dirs/builder/storage" "$work_dirs/builder/static" &&
    rm -fr "$work_dirs/builder/content" && 
    cp -fr "$work_dirs/target/marker/"* "$work_dirs/builder/" && 
  
    hugo -s "$work_dirs/builder/" --config "$work_dirs/configs/main.yaml" -d "$work_dirs/website"
    tree
}