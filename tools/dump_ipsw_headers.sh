#!/usr/bin/env bash
# ==============================================================================
# CarPlaySplit — Dump ObjC headers từ IPSW iOS 26.0.1 (iPhone 11 = iPhone12,1)
# Yêu cầu: ipsw (https://github.com/blacktop/ipsw)
# Cách dùng:
#   ./tools/dump_ipsw_headers.sh /path/to/iPhone12,1_26.0.1_Restore.ipsw ./ios26_dump
# ==============================================================================

set -euo pipefail

if [ $# -lt 1 ]; then
    echo "Usage: $0 <path-to-ipsw-or-dyld_shared_cache> [output_dir]"
    exit 1
fi

INPUT_PATH="$1"
OUT_DIR="${2:-./ios26_headers}"
mkdir -p "$OUT_DIR"

if ! command -v ipsw >/dev/null 2>&1; then
    echo "[!] Không tìm thấy công cụ 'ipsw'. Cài bằng: brew install blacktop/tap/ipsw"
    exit 1
fi

DSC_PATH="$INPUT_PATH"
if [[ "$INPUT_PATH" == *.ipsw ]]; then
    echo "[*] Extracting dyld_shared_cache from IPSW..."
    DSC_DIR="${OUT_DIR}/_dsc"
    mkdir -p "$DSC_DIR"
    ipsw extract --dyld "$INPUT_PATH" --output "$DSC_DIR"
    DSC_PATH=$(find "$DSC_DIR" -maxdepth 3 -name 'dyld_shared_cache_arm64e*' ! -name '*.*' | head -n 1)
    if [ -z "$DSC_PATH" ]; then
        DSC_PATH=$(find "$DSC_DIR" -maxdepth 3 -name 'dyld_shared_cache*' | head -n 1)
    fi
fi

echo "[*] Using dyld_shared_cache: $DSC_PATH"

FRAMEWORKS=(
    "SpringBoard"
    "FrontBoard"
    "FrontBoardServices"
    "BackBoardServices"
    "DashBoard"
    "CarPlayServices"
    "CarPlaySupport"
    "CarPlayUIServices"
    "CarKit"
    "UIKitCore"
)

for fw in "${FRAMEWORKS[@]}"; do
    echo "[*] Dumping ObjC classes for: $fw"
    mkdir -p "${OUT_DIR}/${fw}"
    ipsw dyld objc "$DSC_PATH" --image "$fw" --headers --output "${OUT_DIR}/${fw}" 2>"${OUT_DIR}/${fw}/_dump.log" || {
        echo "    [!] Image '$fw' không tìm thấy hoặc lỗi nhẹ (xem ${OUT_DIR}/${fw}/_dump.log)"
    }
done

echo "[*] Checking BKSDisplayServicesSetScreenBlanked symbol in BackBoardServices..."
ipsw dyld symaddr "$DSC_PATH" "_BKSDisplayServicesSetScreenBlanked" > "${OUT_DIR}/bks_symbols.txt" 2>&1 || true

echo "[*] Filtering key classes into summary..."
{
    echo "=== Matched key headers ==="
    find "$OUT_DIR" -type f -name "*.h" | grep -iE \
        'SBSceneManagerCoordinator|SBMainDisplaySceneManager|SBApplicationController|SBDeviceApplicationSceneHandle|SBDeviceApplicationSceneView|SBSuspendedUnderLockManager|FBSceneManager|FBScene\.h|FBSMutableSceneSettings|FBDisplayManager|UIRootSceneWindow|UIScenePresentation|DBDashboard|DBApplication|DBAppDock|DBIcon|CARSession|CARApplication|CRCarPlayAppDeclaration' \
        | sort || true
} > "${OUT_DIR}/KEY_HEADERS_INDEX.txt"

echo ""
echo "[+] Hoàn tất! Xem chỉ mục các file quan trọng tại: ${OUT_DIR}/KEY_HEADERS_INDEX.txt"
