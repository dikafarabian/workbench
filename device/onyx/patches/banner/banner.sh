#!/usr/bin/env bash

# ======================================================
# 🪧 PATCH — Linker banner URL strip
# ======================================================
# Drops the repository URL from the linker version in the kernel banner (Kleaf builds)
# Make builds already get a clean linker string from the compiler_string core
# Source: https://github.com/erllanggod/88days (main/etc/banner/single-url.patch, unmodified)

BANNER_PATCH="${ROOT_DIR}/device/onyx/patches/banner/banner.patch"

if [ "$BUILD_SYSTEM" != "KLEAF" ]; then
    log "Banner: linker string already cleaned by compiler_string core — skipping"
    return 0
fi

log "🪧 Applying linker banner patch..."
apply_patch "Linker banner" "$BANNER_PATCH" "$KERNEL_SRC" --fuzz=3

log "Linker banner cleaned ✅"
