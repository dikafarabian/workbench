#!/usr/bin/env bash

# ======================================================
# 🪞 Checkpoint Mirrors
# ======================================================

declare -gA MIRROR_SOURCE_URL=(
    [bakasu]="https://github.com/Baka-SU/BakaSU"
    [sukisu_builtin]="https://git.zako.shirkneko.top:20004/shirkneko/SukiSU"
    [ksunext]="https://github.com/pershoot/KernelSU-Next"
    [kowsu]="https://github.com/KOWX712/KernelSU"
    [finasu]="https://github.com/LyraVoid/FinaSU"
    [midorisu]="https://github.com/KOWX712/KernelSU"
    [midorisu_kow]="https://github.com/midori01/KernelSU"
    [ksu]="https://github.com/tiann/KernelSU"
    [susfs_bakasu]="https://gitlab.com/simonpunk/susfs4ksu.git"
    [susfs_sukisu]="https://gitlab.com/simonpunk/susfs4ksu.git"
    [susfs_ksunext]="https://gitlab.com/simonpunk/susfs4ksu.git"
    [susfs_kowsu]="https://gitlab.com/simonpunk/susfs4ksu.git"
    [susfs_finasu]="https://gitlab.com/simonpunk/susfs4ksu.git"
    [susfs_midorisu]="https://gitlab.com/simonpunk/susfs4ksu.git"
    [susfs_ksu]="https://gitlab.com/simonpunk/susfs4ksu.git"
)

declare -gA MIRROR_VERSION_BRANCH=(
    [sukisu_builtin]="main"
    [ksunext]="dev"
    [midorisu_kow]="main"
)

MIRROR_OWNER="${MIRROR_OWNER:-dikafarabian}"

declare -gA MIRROR_REPO=(
    [bakasu]="${MIRROR_OWNER}/BakaSU"
    [sukisu_builtin]="${MIRROR_OWNER}/SukiSU-Nova"
    [ksunext]="${MIRROR_OWNER}/KernelSU-Next"
    [kowsu]="${MIRROR_OWNER}/KowSU"
    [finasu]="${MIRROR_OWNER}/FinaSU"
    [midorisu]="${MIRROR_OWNER}/KowSU"
    [midorisu_kow]="${MIRROR_OWNER}/MidoriSU"
    [ksu]="${MIRROR_OWNER}/KernelSU"
    [susfs_bakasu]="${MIRROR_OWNER}/susfs4ksu"
    [susfs_sukisu]="${MIRROR_OWNER}/susfs4ksu"
    [susfs_ksunext]="${MIRROR_OWNER}/susfs4ksu"
    [susfs_kowsu]="${MIRROR_OWNER}/susfs4ksu"
    [susfs_finasu]="${MIRROR_OWNER}/susfs4ksu"
    [susfs_midorisu]="${MIRROR_OWNER}/susfs4ksu"
    [susfs_ksu]="${MIRROR_OWNER}/susfs4ksu"
)

mirror_source_url() {
    local key="$1" override=""
    case "$key" in
        susfs_*)
            override="$(jq -r --arg variant "${key#susfs_}" --arg version "${KERNEL_VERSION:-}" \
                '.ksu[$variant].susfs_repo[$version] // empty' "$FEATURES_FILE" 2>/dev/null)" || true
            ;;
    esac
    echo "${override:-${MIRROR_SOURCE_URL[$key]:-}}"
}

mirror_forgejo_api() {
    local url host path
    url="$(mirror_source_url "$1")"
    url="${url%.git}"
    host="${url#https://}"
    path="${host#*/}"
    host="${host%%/*}"
    echo "https://${host}/api/v1/repos/${path}"
}

mirror_clone_url() {
    local key="$1"
    [ -n "${MIRROR_REPO[$key]:-}" ] || return 1
    echo "https://github.com/${MIRROR_REPO[$key]}.git"
}

checkpoint_branch() {
    echo "${CHECKPOINT_BRANCH:-${GITHUB_REF_NAME:-main}}"
}

mirror_branch_commit_count() {
    local key="$1" branch url tmp
    branch="${MIRROR_VERSION_BRANCH[$key]:-}"
    [ -n "$branch" ] || return 0
    url="$(mirror_clone_url "$key")" || return 0
    tmp="$(mktemp -d)"
    if run_quiet git clone -q --bare --filter=tree:0 --single-branch -b "$branch" "$url" "$tmp"; then
        git -C "$tmp" rev-list --count HEAD
    fi
    rm -rf "$tmp"
}

mirror_restore_base() {
    local key="$1" target_dir="$2"
    local branch="${MIRROR_VERSION_BRANCH[$key]:-}"
    [ -n "$branch" ] || return 0

    if git -C "$target_dir" rev-parse -q --verify "refs/remotes/origin/${branch}" > /dev/null \
        && git -C "$target_dir" update-ref "refs/heads/${branch}" "refs/remotes/origin/${branch}"; then
        log "mirror: ${key} version base restored from ${branch} ✅"
    else
        warn "mirror: ${key} — ${branch} unavailable, version code may be wrong"
    fi
}

mirror_preseed() {
    local key="$1" target_dir="$2" ref="$3" is_candidate="$4"
    [ "$is_candidate" = "true" ] && return 1
    [ -n "$ref" ] || return 1
    [ -e "$target_dir" ] && return 1
    local url; url="$(mirror_clone_url "$key" 2>/dev/null)" || return 1

    log "mirror: pre-seeding ${key} from ${MIRROR_REPO[$key]}..."
    if ! run_quiet git clone -q --no-checkout "$url" "$target_dir"; then
        warn "mirror: ${key} — mirror not reachable, falling back to upstream clone"
        rm -rf "$target_dir"
        return 1
    fi
    if ! (cd "$target_dir" && git checkout -q "$ref"); then
        warn "mirror: ${key} — ref ${ref:0:12} not found on mirror, falling back to upstream clone"
        rm -rf "$target_dir"
        return 1
    fi
    case "$key" in
        susfs_*) ;;
        *)
            timeout 120 git -C "$target_dir" fetch -q --force --tags "${MIRROR_SOURCE_URL[$key]}" 2>/dev/null \
                || warn "mirror: ${key} — upstream tag refresh failed, version tag may lag"
            ;;
    esac
    log "mirror: ${key} pre-seeded ✅"
    return 0
}
