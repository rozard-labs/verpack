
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

    if [ -n "${meta_sha:-}" ] && git -C target rev-parse --verify "${meta_sha}^{commit}" >/dev/null 2>&1; then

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

    DIRS_LINES=$(echo "$CHANGED_FILES" \
        | awk -F'/' '/^source\/[^/]+\// {print $2}' \
        | sort -u)

    DETECTED_CSV=$(echo "$DIRS_LINES" | paste -sd ',' -)
    ACTIVE_CSV="${queued_dirs:-$DETECTED_CSV}"

    mapfile -t PROFILES < <(
        printf '%s\n' "$ACTIVE_CSV" \
            | tr ',' '\n' \
            | sed 's/^[[:space:]]*//;s/[[:space:]]*$//' \
            | awk 'NF && !seen[$0]++'
    )

    local total="${#PROFILES[@]}"
    local batch_size=2

    if [ "$total" -eq 0 ]; then

        echo "active_dirs=" >> "$GITHUB_OUTPUT"
        echo "change_data=" >> "$GITHUB_OUTPUT"
        echo "runers_list=" >> "$GITHUB_OUTPUT"
        echo "lister_dirs=" >> "$GITHUB_OUTPUT"
        echo "change_json=[]" >> "$GITHUB_OUTPUT"
        echo "change_repo=false" >> "$GITHUB_OUTPUT"
        echo "batchs_have=false" >> "$GITHUB_OUTPUT"
        echo "noders_user=${repo_user:-}" >> "$GITHUB_OUTPUT"
        echo "noders_repo=${repo_name:-}" >> "$GITHUB_OUTPUT"
        echo "Nothing Change/"
        return 0
    fi

    local batch_json remaining_csv rem_count
    batch_json=$(printf '%s\n' "${PROFILES[@]:0:batch_size}" | jq -R . | jq -cs .)
    rem_count=$((total - batch_size))

    if [ "$rem_count" -gt 0 ]; then
        remaining_csv=$(IFS=','; printf '%s' "${PROFILES[*]:batch_size}")
        echo "batchs_have=true" >> "$GITHUB_OUTPUT"
    else
        remaining_csv=""
        echo "batchs_have=false" >> "$GITHUB_OUTPUT"
    fi

    echo "active_dirs=${ACTIVE_CSV}" >> "$GITHUB_OUTPUT"
    echo "change_data=${DETECTED_CSV}" >> "$GITHUB_OUTPUT"
    echo "change_json=${batch_json}" >> "$GITHUB_OUTPUT"
    echo "lister_dirs=${ACTIVE_CSV}" >> "$GITHUB_OUTPUT"
    echo "runers_list=${remaining_csv}" >> "$GITHUB_OUTPUT"
    echo "noders_user=${repo_user:-}" >> "$GITHUB_OUTPUT"
    echo "noders_repo=${repo_name:-}" >> "$GITHUB_OUTPUT"
    echo "change_repo=true" >> "$GITHUB_OUTPUT"
    echo "Have change/: ${ACTIVE_CSV} (batch=${batch_json}, remaining=${remaining_csv})"
}