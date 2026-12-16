#!/usr/bin/env bash
# Al Muhdil Karim <null@yuros.org>
# create release iso

set -euo pipefail


verpack_release_parse_repo_meta() {

    if [ -z "$repo_meta" ] || [[ "$repo_meta" != */* ]]; then
        echo "Invalid repo meta : '$repo_meta'" >&2
        exit 1
    fi

    echo "user=${repo_meta%%/*}" >> "$GITHUB_OUTPUT"
    echo "repo=${repo_meta#*/}" >> "$GITHUB_OUTPUT"
}


verpack_release_check_repo_head() {

    git config --global --add safe.directory "$(pwd)/target"
    git -C target config core.fileMode false

    if [ -n "$meta_sha" ] && git -C target rev-parse --verify "${meta_sha}^{commit}" >/dev/null 2>&1; then

    TARGET_COMMIT=$(git -C target rev-parse "${meta_sha}^{commit}")

        if git -C target rev-parse --verify "${TARGET_COMMIT}~1" >/dev/null 2>&1; then
            CHANGED_FILES=$(git -C target diff --name-only "${TARGET_COMMIT}~1" "$TARGET_COMMIT")
        else
            CHANGED_FILES=$(git -C target diff-tree --no-commit-id --name-only -r "$TARGET_COMMIT")
        fi

    elif git -C target rev-parse --verify "HEAD~1" >/dev/null 2>&1; then

        CHANGED_FILES=$(git -C target diff --name-only HEAD~1 HEAD)
    else

        CHANGED_FILES=$(git -C target ls-tree -r --name-only HEAD)
    fi

    # Ekstrak nama subdirektori tingkat pertama di dalam source/ secara dinamis
    DIRS_LINES=$(echo "$CHANGED_FILES" \
    | awk -F'/' '/^source\/[^/]+\// {print $2}' \
    | sort -u)

    CHANGED_DATA=$(echo "$DIRS_LINES" | paste -sd ',' -)

    if [ -z "$CHANGED_DATA" ]; then

        echo "changed_dirs_data=" >> "$GITHUB_OUTPUT"
        echo "changed_dirs_json=[]" >> "$GITHUB_OUTPUT"
        echo "has_changes=false" >> "$GITHUB_OUTPUT"
        echo "Tidak ada perubahan pada subdirektori di dalam source/"
    else

        CHANGED_JSON=$(printf '%s\n' "$DIRS_LINES" | jq -R . | jq -cs .)
        echo "changed_dirs_data=${CHANGED_DATA}" >> "$GITHUB_OUTPUT"
        echo "changed_dirs_json=${CHANGED_JSON}" >> "$GITHUB_OUTPUT"
        echo "has_changes=true" >> "$GITHUB_OUTPUT"
        echo "Perubahan terdeteksi di source/: ${CHANGED_DATA}"
    fi
}