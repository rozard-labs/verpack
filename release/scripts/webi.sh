#!/usr/bin/env bash
# Al Muhdil Karim <null@yuros.org>
# Build Hugo site with content, static storage, and theme synced from external repos

set -euo pipefail



verpack_release_parse_site_make() {

    git clone $themes builder 
    rm -fr builder/content builder/static
    cp target/marker/* builder/
    mv builder/storage /buider/static
    cd builder &&
    hugo --config config/main.toml
    tree
}