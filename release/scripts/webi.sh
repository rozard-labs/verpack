#!/usr/bin/env bash
# Al Muhdil Karim <null@yuros.org>
# Build Hugo site with content, static storage, and theme synced from external repos

set -euo pipefail

verpack_hugo_log() {
    printf '[hugo] %s\n' "$*"
}

verpack_hugo_err() {
    printf '[hugo:error] %s\n' "$*" >&2
}

verpack_hugo_check_deps() {
    local cmdname_a
    for cmdname_a in git hugo; do
        if ! command -v "$cmdname_a" >/dev/null 2>&1; then
            verpack_hugo_err "Dependency '$cmdname_a' not found"
            return 1
        fi
    done
}

verpack_hugo_sync_git_dir() {
    local repourl_a="$1"
    local repobrn_a="$2"
    local reposub_a="$3"
    local workdir_a="$4"
    local targdir_a="$5"
    local srcpath_a

    if [[ -z "$repourl_a" ]]; then
        verpack_hugo_err "Repository URL is empty for target '$targdir_a'"
        return 1
    fi

    mkdir -p "$workdir_a"

    if [[ ! -d "${workdir_a}/.git" ]]; then
        git clone --filter=blob:none --no-checkout --branch "$repobrn_a" \
            "$repourl_a" "$workdir_a"
        git -C "$workdir_a" sparse-checkout init --cone
    else
        git -C "$workdir_a" fetch --depth=1 origin "$repobrn_a"
        git -C "$workdir_a" checkout -B "$repobrn_a" "origin/${repobrn_a}"
    fi

    if [[ -n "$reposub_a" && "$reposub_a" != "." ]]; then
        git -C "$workdir_a" sparse-checkout set "$reposub_a"
        srcpath_a="${workdir_a}/${reposub_a}"
    else
        srcpath_a="$workdir_a"
    fi

    git -C "$workdir_a" checkout "$repobrn_a"

    if [[ ! -d "$srcpath_a" ]]; then
        verpack_hugo_err "Source path '$srcpath_a' not found"
        return 1
    fi

    mkdir -p "$targdir_a"
    rm -rf "${targdir_a:?}/"*
    cp -a "${srcpath_a}/." "$targdir_a/"
}

verpack_hugo_build() {
    local sitedir_a="$1"
    local outdirx_a="$2"
    local hugoenv_a="$3"
    local themnme_a="$4"
    local -a argslst_a

    argslst_a=(
        --source "$sitedir_a"
        --destination "$outdirx_a"
        --environment "$hugoenv_a"
        --minify
        --cleanDestinationDir
    )

    if [[ -n "$themnme_a" ]]; then
        argslst_a+=(--theme "$themnme_a")
    fi

    hugo "${argslst_a[@]}"
}

verpack_hugo_run_steps() {
    local sitedir_a="$1"
    local outdirx_a="$2"
    local hugoenv_a="$3"
    local conturl_a="$4"
    local contbrn_a="$5"
    local contsub_a="$6"
    local contwrk_a="$7"
    local themurl_a="$8"
    local thembrn_a="$9"
    local themsub_a="${10}"
    local themnme_a="${11}"
    local themwrk_a="${12}"
    local storsub_a="${13}"
    local contdst_a stordst_a

    contdst_a="${sitedir_a}/content"
    stordst_a="${sitedir_a}/static"

    verpack_hugo_check_deps

    verpack_hugo_log "Syncing content '$contsub_a' from $conturl_a ($contbrn_a)"
    verpack_hugo_sync_git_dir \
        "$conturl_a" \
        "$contbrn_a" \
        "$contsub_a" \
        "$contwrk_a" \
        "$contdst_a"

    if [[ -n "$storsub_a" ]]; then
        verpack_hugo_log "Syncing static '$storsub_a' from $conturl_a ($contbrn_a)"
        verpack_hugo_sync_git_dir \
            "$conturl_a" \
            "$contbrn_a" \
            "$storsub_a" \
            "$contwrk_a" \
            "$stordst_a"
    fi

    if [[ -n "$themurl_a" ]]; then
        if [[ -z "$themnme_a" ]]; then
            verpack_hugo_err "Theme name must be set when theme URL is provided"
            return 1
        fi
        verpack_hugo_log "Syncing theme '$themnme_a' from $themurl_a ($thembrn_a)"
        verpack_hugo_sync_git_dir \
            "$themurl_a" \
            "$thembrn_a" \
            "$themsub_a" \
            "$themwrk_a" \
            "${sitedir_a}/themes/${themnme_a}"
    fi

    verpack_hugo_log "Building Hugo site into $outdirx_a"
    verpack_hugo_build "$sitedir_a" "$outdirx_a" "$hugoenv_a" "$themnme_a"
    verpack_hugo_log "Done"
}

verpack_release_parse_site_make() {
    local sitedir_a outdirx_a hugoenv_a conturl_a contbrn_a contsub_a contwrk_a
    local themurl_a thembrn_a themsub_a themnme_a themwrk_a storsub_a retcode_a statout_a

    sitedir_a="${hugosited:-$(pwd)}"
    outdirx_a="${hugooutdr:-$(pwd)/public}"
    hugoenv_a="${hugoenv_a:-production}"

    conturl_a="${contrepoa:-}"
    contbrn_a="${contbrnch:-main}"
    contsub_a="${contsubdr:-marker/content}"
    contwrk_a="${contwkdir:-/tmp/hugo-content-src}"
    storsub_a="${storsubdr:-marker/storage}"

    themurl_a="${themrepoa:-https://github.com/rozard-labs/maldive.git}"
    thembrn_a="${thembrnch:-main}"
    themsub_a="${themsubdr:-.}"
    themnme_a="${themnamea:-maldive}"
    themwrk_a="${themwkdir:-/tmp/hugo-theme-maldive}"

    set +e
    verpack_hugo_run_steps \
        "$sitedir_a" \
        "$outdirx_a" \
        "$hugoenv_a" \
        "$conturl_a" \
        "$contbrn_a" \
        "$contsub_a" \
        "$contwrk_a" \
        "$themurl_a" \
        "$thembrn_a" \
        "$themsub_a" \
        "$themnme_a" \
        "$themwrk_a" \
        "$storsub_a"
    retcode_a=$?
    set -e

    statout_a="failure"
    if [[ "$retcode_a" -eq 0 ]]; then
        statout_a="success"
    fi

    if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
        printf 'status=%s\n' "$statout_a" >> "$GITHUB_OUTPUT"
    fi

    if [[ "$retcode_a" -ne 0 ]]; then
        return "$retcode_a"
    fi
}