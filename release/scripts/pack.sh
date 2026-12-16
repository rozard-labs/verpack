#!/usr/bin/env bash
# Al Muhdil Karim <null@yuros.org>
# create release iso

set -euo pipefail


verpack_release_parse_repo_meta() {

    # Node repository metadata in "owner/repo" format from client_payload.node_repo
    local repo_srcx="${repo_meta:-}"

    if [ -z "$repo_srcx" ] || [[ "$repo_srcx" != */* ]]; then
        echo "Invalid repo meta : '$repo_srcx'" >&2
        exit 1
    fi

    echo "user=${repo_srcx%%/*}" >> "$GITHUB_OUTPUT"
    echo "repo=${repo_srcx#*/}" >> "$GITHUB_OUTPUT"
}


verpack_release_check_repo_head() {

    # Runner root directory, target commit SHA, queued profile CSV, and node repo owner/name
    local wrk_root sha_hash que_dirs usr_name rep_name
    wrk_root="$(pwd)"
    sha_hash="${meta_sha:-}"
    que_dirs="${queued_dirs:-}"
    usr_name="${repo_user:-}"
    rep_name="${repo_name:-}"

    git config --global --add safe.directory "${wrk_root}/target"
    git -C target config core.fileMode false

    if [ -n "$sha_hash" ] && git -C target rev-parse --verify "${sha_hash}^{commit}" >/dev/null 2>&1; then

        # Resolved target commit hash and list of changed file paths for that commit
        local tgt_comm chg_list
        tgt_comm=$(git -C target rev-parse "${sha_hash}^{commit}")

        if git -C target rev-parse --verify "${tgt_comm}~1" >/dev/null 2>&1; then

            chg_list=$(git -C target diff --name-only "${tgt_comm}~1" "$tgt_comm")
        else

            chg_list=$(git -C target diff-tree --no-commit-id --name-only -r "$tgt_comm")
        fi

    elif git -C target rev-parse --verify "HEAD~1" >/dev/null 2>&1; then

        chg_list=$(git -C target diff --name-only HEAD~1 HEAD)
    else

        chg_list=$(git -C target ls-tree -r --name-only HEAD)
    fi

    # Raw diff folder lines, detected CSV list, and active CSV list to process
    local dir_rows det_list act_list
    dir_rows=$(echo "$chg_list" \
        | awk -F'/' '/^source\/[^/]+\// {print $2}' \
        | sort -u)

    det_list=$(echo "$dir_rows" | paste -sd ',' -)
    act_list="${que_dirs:-$det_list}"

    # Deduplicated list of existing OS profile directories scheduled for release builds
    local -a prof_arr
    local prof_dir
    prof_arr=()
    while IFS= read -r prof_dir; do
        if [ -d "${wrk_root}/target/source/${prof_dir}" ]; then
            prof_arr+=("$prof_dir")
        fi
    done < <(
        printf '%s\n' "$act_list" \
            | tr ',' '\n' \
            | sed 's/^[[:space:]]*//;s/[[:space:]]*$//' \
            | awk 'NF && !seen[$0]++'
    )

    # Total active profile count and batch size per workflow iteration
    local tot_cnt bch_size
    tot_cnt="${#prof_arr[@]}"
    bch_size=2

    if [ "$tot_cnt" -eq 0 ]; then

        echo "active_dirs=" >> "$GITHUB_OUTPUT"
        echo "change_data=" >> "$GITHUB_OUTPUT"
        echo "runers_list=" >> "$GITHUB_OUTPUT"
        echo "lister_dirs=" >> "$GITHUB_OUTPUT"
        echo "change_json=[]" >> "$GITHUB_OUTPUT"
        echo "change_repo=false" >> "$GITHUB_OUTPUT"
        echo "batchs_have=false" >> "$GITHUB_OUTPUT"
        echo "noders_user=${usr_name}" >> "$GITHUB_OUTPUT"
        echo "noders_repo=${rep_name}" >> "$GITHUB_OUTPUT"
        echo "Nothing Change/"
        return 0
    fi

    # Active profile CSV, batch JSON array, remaining profile CSV, and remaining item count
    local act_csv bch_json rem_list rem_cnt
    act_csv=$(IFS=','; printf '%s' "${prof_arr[*]}")
    bch_json=$(printf '%s\n' "${prof_arr[@]:0:bch_size}" | jq -R . | jq -cs .)
    rem_cnt=$((tot_cnt - bch_size))

    if [ "$rem_cnt" -gt 0 ]; then
        rem_list=$(IFS=','; printf '%s' "${prof_arr[*]:bch_size}")
        echo "batchs_have=true" >> "$GITHUB_OUTPUT"
    else
        rem_list=""
        echo "batchs_have=false" >> "$GITHUB_OUTPUT"
    fi

    echo "active_dirs=${act_csv}" >> "$GITHUB_OUTPUT"
    echo "change_data=${det_list}" >> "$GITHUB_OUTPUT"
    echo "change_json=${bch_json}" >> "$GITHUB_OUTPUT"
    echo "lister_dirs=${act_csv}" >> "$GITHUB_OUTPUT"
    echo "runers_list=${rem_list}" >> "$GITHUB_OUTPUT"
    echo "noders_user=${usr_name}" >> "$GITHUB_OUTPUT"
    echo "noders_repo=${rep_name}" >> "$GITHUB_OUTPUT"
    echo "change_repo=true" >> "$GITHUB_OUTPUT"
    echo "Have change/: ${act_csv} (batch=${bch_json}, remaining=${rem_list})"
}


verpack_release_mark_head_built() {

    # Runner working root, active profile directory, target SHA, and update flag
    local wrk_root prf_name bld_shax set_flag st_rel st_file bld_date
    wrk_root="$(pwd)"
    prf_name="${os_chapt:-${os_profile:-latest}}"
    bld_shax="${meta_sha:-${sha_hash:-}}"
    set_flag="${head_set:-${head_push:-${push_target_head:-false}}}"
    st_rel="${mark_path:-${head_mark_file:-release/built-heads.json}}"
    st_file="${wrk_root}/target/${st_rel}"
    bld_date="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"

    if [ ! -d "${wrk_root}/target" ]; then
        echo "Error: target repository directory not found at ${wrk_root}/target" >&2
        return 1
    fi

    local iso_dir
    iso_dir="${iso_output_dir:-$(realpath -m "${wrk_root}/release/output/${prf_name}")}"
    if [ ! -d "$iso_dir" ] || ! compgen -G "${iso_dir}/*.iso" >/dev/null; then
        echo "Error: no built ISO found in ${iso_dir}; skipping HEAD update" >&2
        return 1
    fi

    mkdir -p "$(dirname "$st_file")"
    if [ ! -f "$st_file" ]; then
        printf '{}\n' > "$st_file"
    fi

    if command -v jq >/dev/null 2>&1; then
        jq --arg dir "$prf_name" --arg sha "$bld_shax" --arg ts "$bld_date" \
            '.[$dir] = {sha: $sha, updated_at: $ts}' "$st_file" > "${st_file}.tmp"
        mv "${st_file}.tmp" "$st_file"
    else
        printf '%s:%s:%s\n' "$prf_name" "$bld_shax" "$bld_date" >> "${st_file}.log"
    fi

    if [ "$set_flag" = "true" ] && [ -d "${wrk_root}/target/.git" ]; then
        git config --global --add safe.directory "${wrk_root}/target"
        git -C "${wrk_root}/target" config user.name "${git_user_name:-verpack-bot}"
        git -C "${wrk_root}/target" config user.email "${git_user_email:-bot@users.noreply.github.com}"
        git -C "${wrk_root}/target" add "$st_rel"
        if ! git -C "${wrk_root}/target" diff --cached --quiet; then
            git -C "${wrk_root}/target" commit -m "chore(release): update built HEAD for ${prf_name}"
            git -C "${wrk_root}/target" push
        fi
    fi
}


verpack_release_build_chaptered() {

    # Runner working root directory when the build function is invoked
    local wrk_root
    wrk_root="$(pwd)"

    # Active OS profile name and raw source path for the profile
    local prf_name="${os_chapt:-${os_profile:-latest}}"
    local raw_srcx="${src_path:-${source_path:-${wrk_root}/target/source/${prf_name}}}"

    # Resolved paths for profile source, airootfs overlay, mkarchiso workdir, and ISO output
    local src_inst tgt_srce tgt_wrkr tgt_outp
    src_inst="$(realpath -m "$raw_srcx")"
    tgt_srce="${src_inst}/airootfs"
    tgt_wrkr="$(realpath -m "${wrk_root}/release/worker/${prf_name}")"
    tgt_outp="$(realpath -m "${wrk_root}/release/output/${prf_name}")"

    # Use sudo when non-root so the same function runs on sudo hosts and root containers
    local -a priv_cmd=()
    if [ "$(id -u)" -ne 0 ] && command -v sudo >/dev/null 2>&1; then
        priv_cmd=(sudo)
    fi

    if [ ! -d "$src_inst" ] || [ ! -f "${src_inst}/profiledef.sh" ]; then
        echo "Error: invalid archiso profile at $src_inst (missing profiledef.sh)" >&2
        return 1
    fi

    if [ ! -d "$tgt_srce" ]; then
        echo "Error: folder airootfs not found at $tgt_srce" >&2
        return 1
    fi

    # Support packages.x86_64 (archiso standard) or fallback to packages.txt
    local pkg_list
    if [ -f "${src_inst}/packages.x86_64" ]; then
        pkg_list="${src_inst}/packages.x86_64"
    elif [ -f "${src_inst}/packages.txt" ]; then
        pkg_list="${src_inst}/packages.txt"
    else
        echo "Error: package list not found at ${src_inst}/packages.x86_4 or packages.txt" >&2
        return 1
    fi

    # shortcut: skips pacman-key init inside container; upgrade to full keyring setup if offline/custom repos fail
    local pkg_cach="${tgt_srce}/var/cache/pacman"
    "${priv_cmd[@]}" mkdir -p "$pkg_cach"
    "${priv_cmd[@]}" pacman -Sy --noconfirm
    "${priv_cmd[@]}" pacman -Sw --noconfirm --cachedir "$pkg_cach" - < <(
        grep -v '^[[:space:]]*#' "$pkg_list" | awk 'NF'
    )

    # Build local repo DB only when downloaded zst packages exist
    shopt -s nullglob
    local -a pkg_zsts=("${pkg_cach}"/*.pkg.tar.zst)
    shopt -u nullglob
    if [ "${#pkg_zsts[@]}" -gt 0 ]; then
        "${priv_cmd[@]}" repo-add "${pkg_cach}/radova-package.db.tar.gz" "${pkg_zsts[@]}"
    fi

    "${priv_cmd[@]}" rm -rf "$tgt_wrkr"
    mkdir -p "$tgt_wrkr" "$tgt_outp"

    "${priv_cmd[@]}" mkarchiso -v -w "$tgt_wrkr" -o "$tgt_outp" "$src_inst"

    if [ -d "$tgt_wrkr" ]; then
        "${priv_cmd[@]}" rm -rf "$tgt_wrkr"
    fi
}


verpack_release_make_containers() {

    # Runner working root directory and default profile/source values for container build
    local wrk_root chp_name raw_srcx
    wrk_root="$(pwd)"
    chp_name="${os_chapt:-${os_profile:-latest}}"
    raw_srcx="${src_path:-${source_path:-${wrk_root}/target/source/${chp_name}}}"

    # shortcut: runs archiso inside privileged archlinux container; use a prebuilt image when build speed matters
    docker run --rm --privileged \
        -v "${wrk_root}:/work" \
        -w /work \
        -e os_chapt="$chp_name" \
        -e src_path="$raw_srcx" \
        archlinux:latest \
        bash -lc '
          pacman -Syu --noconfirm archiso base-devel git sudo
          source /work/release/scripts/pack.sh
          verpack_release_build_chaptered
        '
}


verpack_release_repository_push() {

    # Runner working root directory during artifact upload
    local wrk_root
    wrk_root="$(pwd)"

    # Access key and secret key credentials for Internet Archive CLI authentication
    local ia_key_a="${inar_acc:-${ia_akey:-${ia_access_key:-}}}"
    local ia_key_b="${inar_sec:-${ia_skey:-${ia_secret_key:-}}}"

    # SourceForge SSH username, remote rsync path, private key secret, and temp key file path
    local sf_login="${sofr_usr:-${sf_user:-}}"
    local sf_pathx="${sofr_pth:-${sf_path:-${sf_repo_path:-}}}"
    local sf_pkeyx="${sofr_key:-${sf_skey:-${sf_ssh_key:-}}}"
    local sf_sshke="${HOME}/.ssh/id_ed25519_sf"

    # OS profile directory name, Internet Archive item identifier, and ISO output folder
    local prof_dir slug_tag iso_base
    prof_dir="${os_chapt:-${os_profile:-latest}}"
    slug_tag="${ia_item_prefix:-radova-iso}-${prof_dir}"
    iso_base="${iso_output_dir:-$(realpath -m "${wrk_root}/release/output/${prof_dir}")}"

    if [ ! -d "$iso_base" ]; then
        echo "Error: ISO output directory not found at $iso_base" >&2
        return 1
    fi

    # 1. Upload to Internet Archive (requires ia CLI and IAMARKET/IAS3 credentials)
    if command -v ia >/dev/null 2>&1 && [ -n "$ia_key_a" ] && [ -n "$ia_key_b" ]; then
        ia configure --iam-access-key "$ia_key_a" --iam-secret-key "$ia_key_b"
        ia upload "$slug_tag" "$iso_base" --no-derive
    else
        echo "Warning: Internet Archive CLI or credentials not set; skipping IA upload for $iso_base" >&2
    fi

    # 2. Upload to SourceForge via rsync using the SSH private key from secret
    if [ -n "$sf_login" ] && [ -n "$sf_pathx" ] && [ -n "$sf_pkeyx" ]; then
        mkdir -p "${HOME}/.ssh"
        chmod 700 "${HOME}/.ssh"
        printf '%s\n' "$sf_pkeyx" > "$sf_sshke"
        chmod 600 "$sf_sshke"
        ssh-keyscan -H frs.sourceforge.net >> "${HOME}/.ssh/known_hosts" 2>/dev/null
        trap 'rm -f "$sf_sshke"' RETURN

        rsync -avh --progress \
            -e "ssh -i $sf_sshke -o BatchMode=yes" \
            "${iso_base}/" "${sf_login}@frs.sourceforge.net:${sf_pathx}/"
    else
        echo "Warning: SourceForge credentials, target path, or SSH key secret not set; skipping SF upload for $iso_base" >&2
    fi
}