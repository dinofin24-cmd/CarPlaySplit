#!/usr/bin/env bash
# ==============================================================================
# CarPlaySplit — Script kiểm tra môi trường & thu thập log trên iPhone 11
# Target: iPhone 11 (A13 arm64e) · iOS 26.0.1 · Dopamine 3.0 Rootless
# Cách chạy: ssh mobile@<IP_IPHONE> 'bash -s' < tools/inspect_ios26_ssh.sh
# ==============================================================================

set -u

JBROOT="/var/jb"
if [ ! -d "$JBROOT" ]; then
    JBROOT=""
fi

OUT_DIR="${JBROOT}/tmp/carplaysplit_diag"
mkdir -p "$OUT_DIR"
REPORT="${OUT_DIR}/env_report.txt"

{
    echo "============================================================"
    echo " CarPlaySplit Diagnostics Report"
    echo " Timestamp: $(date -u '+%Y-%m-%d %H:%M:%S UTC')"
    echo "============================================================"
    echo ""

    echo "[1] Device & OS Info"
    uname -a 2>/dev/null || true
    sw_vers 2>/dev/null || true
    sysctl -n hw.machine hw.model hw.cpufamily hw.memsize 2>/dev/null || true
    echo ""

    echo "[2] Jailbreak & Rootless Environment"
    echo "JBROOT=${JBROOT}"
    ls -ld /var/jb /var/jb/Library/MobileSubstrate/DynamicLibraries 2>/dev/null || true
    if command -v dpkg >/dev/null 2>&1; then
        echo "--- Installed core packages (ellekit / preferenceloader / carplay*) ---"
        dpkg -l 2>/dev/null | grep -iE 'ellekit|substrate|preferenceloader|carplay|dopamine|libroot' || true
    fi
    echo ""

    echo "[3] Active Processes (SpringBoard / CarPlay / backboardd)"
    ps aux 2>/dev/null | grep -iE 'SpringBoard|CarPlay|backboardd|mediaserverd' | grep -v grep || true
    echo ""

    echo "[4] CarPlay App & Private Frameworks on Disk"
    ls -ld /System/Library/CoreServices/CarPlay.app 2>/dev/null || true
    ls -ld /System/Library/PrivateFrameworks/DashBoard.framework 2>/dev/null || true
    ls -ld /System/Library/PrivateFrameworks/CarPlayServices.framework 2>/dev/null || true
    ls -ld /System/Library/PrivateFrameworks/CarPlaySupport.framework 2>/dev/null || true
    ls -ld /System/Library/PrivateFrameworks/CarKit.framework 2>/dev/null || true
    ls -ld /System/Library/PrivateFrameworks/FrontBoard.framework 2>/dev/null || true
    ls -ld /System/Library/PrivateFrameworks/SpringBoard.framework 2>/dev/null || true
    echo ""

    echo "[5] CarPlayProbe Reports (if CarPlayProbe.deb is installed)"
    for f in "${JBROOT}"/tmp/carplaysplit_probe_*.txt; do
        if [ -f "$f" ]; then
            echo "Found probe report: $f ($(wc -l < "$f") lines)"
        fi
    done
    echo ""

    echo "[6] Recent Crash Logs (SpringBoard / CarPlay)"
    ls -lt /var/mobile/Library/Logs/CrashReporter/ 2>/dev/null | grep -iE 'SpringBoard|CarPlay' | head -n 15 || true
    echo ""
} | tee "$REPORT"

echo "------------------------------------------------------------"
echo "Report saved to: $REPORT"
echo ""
echo "Gợi ý xem log live của CarPlaySplit / CarPlayProbe:"
echo "  log stream --style compact --predicate 'subsystem == \"com.carplaysplit\" OR process == \"SpringBoard\" OR process == \"CarPlay\"'"
echo "------------------------------------------------------------"
