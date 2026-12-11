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
    [kowsu]="${MIRROR_OWNER}/KernelSU"
    [finasu]="${MIRROR_OWNER}/FinaSU"
    [midorisu]="${MIRROR_OWNER}/KernelSU"
    [midorisu_kow]="${MIRROR_OWNER}/KernelSU"
    [ksu]="${MIRROR_OWNER}/KernelSU"
    [susfs_bakasu]="${MIRROR_OWNER}/susfs4ksu-mirror"
    [susfs_sukisu]="${MIRROR_OWNER}/susfs4ksu-mirror"
    [susfs_ksunext]="${MIRROR_OWNER}/susfs4ksu-mirror"
    [susfs_kowsu]="${MIRROR_OWNER}/susfs4ksu-mirror"
    [susfs_finasu]="${MIRROR_OWNER}/susfs4ksu-mirror"
    [susfs_midorisu]="${MIRROR_OWNER}/susfs4ksu-mirror"
    [susfs_ksu]="${MIRROR_OWNER}/susfs4ksu-mirror"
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

mirror_push_url() {
    local key="$1"
    [ -n "${MIRROR_REPO[$key]:-}" ] || return 1
    [ -n "${PERSONAL_TOKEN:-}" ] || return 1
    echo "https://x-access-token:${PERSONAL_TOKEN}@github.com/${MIRROR_REPO[$key]}.git"
}

checkpoint_branch() {
    echo "${CHECKPOINT_BRANCH:-${GITHUB_REF_NAME:-main}}"
}

mirror_label() {
    local label branch
    label="$(resolve_android_version)-${KERNEL_VERSION}"
    branch="$(checkpoint_branch)"
    if [ "$branch" = "main" ]; then
        echo "$label"
    else
        echo "${label}-${branch//\//-}"
    fi
}

mirror_branch() {
    echo "pin/$2/$1"
}

mirror_promote() {
    local key="$1" ref="$2" version_label="$3"
    local src; src="$(mirror_source_url "$key")"
    local dst; dst="$(mirror_push_url "$key" 2>/dev/null)" || true
    [ -n "$src" ] && [ -n "$dst" ] || return 0

    log "mirror: copying ${key} commit ${ref:0:12} to $(mirror_branch "$key" "$version_label") on ${MIRROR_REPO[$key]}..."
    local tmp; tmp="$(mktemp -d)"
    local rc=0
    (
        cd "$tmp" || exit 1
        git init -q
        git remote add src "$src"
        git remote add dst "$dst"
        run_quiet git fetch src "$ref" || exit 1
        git push -q dst "${ref}:refs/heads/$(mirror_branch "$key" "$version_label")" --force
    ) || rc=$?
    rm -rf "$tmp"
    [ "$rc" -eq 0 ] \
        && log "mirror: ${key} mirrored ✅" \
        || warn "mirror: ${key} — copy to mirror failed (non-fatal, manifest pin was still updated)"
}

mirror_sync() {
    local key="$1" ref="$2" version_label="$3"
    local url; url="$(mirror_clone_url "$key" 2>/dev/null)" || return 0
    local mirrored_ref
    mirrored_ref="$(git ls-remote --heads "$url" "refs/heads/$(mirror_branch "$key" "$version_label")" 2>/dev/null | awk '{print $1}')" || true
    [ "$mirrored_ref" = "$ref" ] && return 0
    mirror_promote "$key" "$ref" "$version_label"
}

mirror_base_commit_count() {
    local key="$1" version_label="$2"
    local url; url="$(mirror_clone_url "$key")" || return 0
    local tmp; tmp="$(mktemp -d)"
    if run_quiet git clone -q --bare --filter=tree:0 --single-branch -b "$(mirror_base_branch "$key" "$version_label")" "$url" "$tmp"; then
        git -C "$tmp" rev-list --count HEAD
    fi
    rm -rf "$tmp"
}

mirror_base_branch() {
    echo "base/$2/$1"
}

mirror_sync_base() {
    local key="$1" version_label="$2"
    local branch="${MIRROR_VERSION_BRANCH[$key]:-}"
    [ -n "$branch" ] || return 0
    local src; src="$(mirror_source_url "$key")"
    local url; url="$(mirror_clone_url "$key")" || return 0
    local dst; dst="$(mirror_push_url "$key")" || return 0
    local base; base="$(mirror_base_branch "$key" "$version_label")"

    local tip
    tip="$(timeout 60 git ls-remote --heads "$src" "refs/heads/${branch}" 2>/dev/null | awk '{print $1}')" || true
    if [ -z "$tip" ]; then
        warn "mirror: ${key} — upstream ${branch} unreachable, ${base} not refreshed"
        return 0
    fi
    local mirrored
    mirrored="$(git ls-remote --heads "$url" "refs/heads/${base}" 2>/dev/null | awk '{print $1}')" || true
    [ "$mirrored" = "$tip" ] && return 0

    local tmp; tmp="$(mktemp -d)"
    if (
        cd "$tmp" || exit 1
        git init -q --bare
        run_quiet timeout "${MIRROR_BASE_FETCH_TIMEOUT:-180}" git fetch "$src" "$tip" || exit 1
        git push -q "$dst" "${tip}:refs/heads/${base}" --force
    ); then
        log "mirror: ${key} ${base} -> ${tip:0:12} ✅"
    else
        warn "mirror: ${key} — failed to refresh ${base} (non-fatal)"
    fi
    rm -rf "$tmp"
}

mirror_restore_base() {
    local key="$1" target_dir="$2" version_label="$3"
    local branch="${MIRROR_VERSION_BRANCH[$key]:-}"
    [ -n "$branch" ] || return 0
    local url; url="$(mirror_clone_url "$key")" || return 0
    local base; base="$(mirror_base_branch "$key" "$version_label")"

    if run_quiet git -C "$target_dir" fetch -q "$url" "refs/heads/${base}" \
        && git -C "$target_dir" update-ref "refs/heads/${branch}" FETCH_HEAD \
        && git -C "$target_dir" update-ref "refs/remotes/origin/${branch}" FETCH_HEAD; then
        log "mirror: ${key} version base restored from ${base} ✅"
    else
        warn "mirror: ${key} — ${base} unavailable, version code may be wrong"
    fi
}

mirror_preseed() {
    local key="$1" target_dir="$2" ref="$3" is_candidate="$4" version_label="$5"
    [ "$is_candidate" = "true" ] && return 1
    [ -n "$ref" ] || return 1
    [ -e "$target_dir" ] && return 1
    local url; url="$(mirror_clone_url "$key" 2>/dev/null)" || return 1

    log "mirror: pre-seeding ${key} from $(mirror_branch "$key" "$version_label") on ${MIRROR_REPO[$key]}..."
    if ! run_quiet git clone -q -b "$(mirror_branch "$key" "$version_label")" "$url" "$target_dir"; then
        warn "mirror: ${key} — mirror branch not found/reachable, falling back to upstream clone"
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
