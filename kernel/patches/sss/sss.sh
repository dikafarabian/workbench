#!/usr/bin/env bash

# ======================================================
# ⚡ PATCH — sss (CPUFreq governor)
# ======================================================
# Built-in governor selectable per policy at runtime, schedutil stays the default
# Source: https://github.com/erllanggod/88days (main/etc/kabi/sss.patch, unmodified)

SSS_PATCH="${ROOT_DIR}/kernel/patches/sss/sss.patch"

log "⚡ Applying sss CPUFreq governor patch..."
apply_patch "sss governor" "$SSS_PATCH" "$KERNEL_SRC" --fuzz=3
gki_defconfig_enable CONFIG_CPU_FREQ_GOV_SSS

log "sss CPUFreq governor integrated ✅"
