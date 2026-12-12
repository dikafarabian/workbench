#!/usr/bin/env bash

# ======================================================
# 🔑 ROOT SOLUTION — Shared Steps
# ======================================================
# Steps every variant in variants/ runs: mirror clone, setup, version, configs

source "${ROOT_DIR}/kernel/ksu/checkpoint/mirrors.sh"

ksu_patcher() {
    python3 "${ROOT_DIR}/kernel/ksu/variants/${KERNEL_VARIANT,,}/$1" "${@:2}"
}

ksu_fall_back_to_pin() {
    local key="$1" ref_var="${1^^}_REF" candidate_var="CANDIDATE_${1^^}" pin
    [ "${!candidate_var:-false}" = "true" ] || return 1
    pin="$(jq -r ".${key}.pin // empty" "${ROOT_DIR}/kernel/ksu/manifests/$(resolve_android_version)-${KERNEL_VERSION}.json")"
    [ -n "$pin" ] || return 1
    warn "${key}: candidate ${!ref_var:0:12} unreachable — falling back to pin ${pin:0:12}"
    rm -rf "$KSU_DIR"
    export "${ref_var}=${pin}" "${candidate_var}=false"
    github_env "$ref_var" "$pin"
    github_env "$candidate_var" "false"
}

ksu_integrate() {
    local name="$1" setup_url="$2" setup_ref="$3" key="$4" pinned_var="${4^^}_REF"
    log "Integrating ${name}..."
    cd "$KERNEL_SRC"
    if ! mirror_clone "$key" "$KSU_DIR" "$setup_ref"; then
        ksu_fall_back_to_pin "$key" || error "${name}: ${setup_ref:0:12} not found on the mirror!"
        setup_ref="${!pinned_var}"
        mirror_clone "$key" "$KSU_DIR" "$setup_ref" || error "${name}: pin ${setup_ref:0:12} not found on the mirror!"
    fi
    if ! try_upstream_setup "$name" "$setup_url" "$setup_ref"; then
        ksu_fall_back_to_pin "$key" || error "${name}: setup.sh failed!"
        setup_ref="${!pinned_var}"
        mirror_clone "$key" "$KSU_DIR" "$setup_ref" || error "${name}: pin ${setup_ref:0:12} not found on the mirror!"
        run_upstream_setup "$name" "$setup_url" "$setup_ref"
    fi
    [ -d "$KSU_DIR" ] || error "${name}: $(basename "$KSU_DIR") dir not found after setup!"
    verify_pinned_ref "$name" "$KSU_DIR" "$setup_ref"
    mirror_restore_base "$key" "$KSU_DIR"
    cd "$ROOT_DIR"
    log "${name} integrated ✅"
}

ksu_resolve_tag() {
    local default_tag="$1" rev="${2:-HEAD}"
    KSU_TAG_NAME=$(git -C "$KSU_DIR" describe --tags --abbrev=0 "$rev" 2>/dev/null || echo "$default_tag")
}

ksu_publish_version() {
    KSU_UAPI_VERSION="$(ksu_uapi_version "$KSU_DIR")"
    VARIANT_VERSION_DISPLAY="$(format_ksu_version "$KSU_TAG_NAME" "${KSU_VERSION_CODE:-}" "$KSU_UAPI_VERSION")"
    log "Version: ${VARIANT_VERSION_DISPLAY}"
}

ksu_apply_pinned_commit() {
    local key="$1" offset="$2" label="$3" ref_var="${1^^}_REF"
    local ref="${!ref_var:-}" suffix="" patch_file mirror_url
    [ -n "$ref" ] || error "${label}: no ${key} ref resolved!"
    [ "$offset" -eq 0 ] || suffix="~${offset}"
    mirror_url="$(mirror_clone_url "$key")" || error "${label}: no mirror configured for ${key}!"
    patch_file="$(mktemp)"
    fetch -o "$patch_file" "${mirror_url%.git}/commit/${ref}${suffix}.patch" \
        || error "${label}: failed to download ${ref:0:12}${suffix} from the mirror!"
    [ -s "$patch_file" ] || error "${label}: ${ref:0:12}${suffix} patch is empty!"
    log "${label}: ${ref:0:12}${suffix} from mirror"
    apply_patch "$label" "$patch_file" "$KSU_DIR" --fuzz=3
    rm -f "$patch_file"
}

ksu_enable_configs() {
    log "Enabling KSU configs..."
    gki_defconfig_enable "$@"
    log "Configs enabled ✅"
}
