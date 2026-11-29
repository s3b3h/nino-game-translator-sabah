#!/bin/sh
# SPDX-License-Identifier: AGPL-3.0-only
# Copyright (C) 2026 Nino contributors
# Xcode projesini üretir. NINO_CORE verilmezse ~/Desktop/NinoCore kullanılır.
set -e
cd "$(dirname "$0")/.."
export NINO_CORE="${NINO_CORE:-$HOME/Desktop/NinoCore}"
[ -f "$NINO_CORE/Package.swift" ] || { echo "NinoCore bulunamadı: $NINO_CORE" >&2; exit 1; }
xcodegen generate
