#!/usr/bin/env bash
# Al Muhdil Karim <null@yuros.org>
# create release iso

set -euo pipefail


verpack_release_parse_repo_meta() {

    if [ -z "$repo_meta" ] || [[ "$repo_meta" != */* ]]; then
        echo "Invalid repo meta : '$repo_meta'" >&2
        exit 1
    fi

    echo "user=${FULLrepo_meta_REPO%%/*}" >> "$GITHUB_OUTPUT"
    echo "repo=${repo_meta#*/}" >> "$GITHUB_OUTPUT"
}