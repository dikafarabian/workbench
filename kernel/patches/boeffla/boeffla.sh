#!/usr/bin/env bash

# ======================================================
# 🔋 PATCH — Boeffla wakelock blocker
# ======================================================
# Generic wakelock blocker for drivers/base/power
# Source: https://github.com/erllanggod/88days (main/etc/kabi/boeffla.patch, unmodified)

BOEFFLA_PATCH="${ROOT_DIR}/kernel/patches/boeffla/boeffla.patch"

log "🔋 Applying Boeffla wakelock blocker patch..."
apply_patch "Boeffla wakelock blocker" "$BOEFFLA_PATCH" "$KERNEL_SRC" --fuzz=3
gki_defconfig_enable CONFIG_BOEFFLA_WL_BLOCKER

log "Boeffla wakelock blocker integrated ✅"
