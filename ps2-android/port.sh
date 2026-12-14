#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PS2RECOMP_DIR=""
ELF_NAME=""
DRY_RUN=0

usage() {
    cat >&2 <<'EOF'
Usage: port.sh --ps2recomp <PS2Recomp-dir> --elf <elf-name> [--dry-run]
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --ps2recomp)
            if [[ $# -lt 2 || -z "$2" ]]; then
                echo "Error: --ps2recomp requires a directory argument" >&2
                usage
                exit 2
            fi
            PS2RECOMP_DIR="$2"
            shift 2
            ;;
        --elf)
            if [[ $# -lt 2 || -z "$2" ]]; then
                echo "Error: --elf requires an ELF name (e.g. SLUS_215.03)" >&2
                usage
                exit 2
            fi
            ELF_NAME="$2"
            shift 2
            ;;
        --dry-run)
            DRY_RUN=1
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo "Error: unknown option: $1" >&2
            usage
            exit 2
            ;;
    esac
done

if [[ -z "$PS2RECOMP_DIR" || -z "$ELF_NAME" ]]; then
    echo "Error: --ps2recomp and --elf are required" >&2
    usage
    exit 2
fi

ANDROID_DIR="${PS2RECOMP_DIR%/}/android"
if [[ ! -f "$ANDROID_DIR/settings.gradle" ]]; then
    echo "Error: missing $ANDROID_DIR/settings.gradle; pass a valid PS2Recomp directory" >&2
    exit 2
fi

ELF_BASE="$(basename "$ELF_NAME")"
OUT_DIR="$SCRIPT_DIR/out"
OUT_APK="$OUT_DIR/${ELF_BASE}.apk"
DEVICE_FILES_DIR="/storage/emulated/0/Android/data/com.ps2x.runner/files"

run_cmd() {
    printf '+ %s\n' "$*"
    if [[ "$DRY_RUN" -eq 0 ]]; then
        "$@"
    fi
}

printf '+ cd %s\n' "$ANDROID_DIR"
if [[ "$DRY_RUN" -eq 0 ]]; then
    cd "$ANDROID_DIR"
fi

if [[ ! -f "$ANDROID_DIR/gradlew" ]]; then
    run_cmd gradle wrapper --gradle-version 8.9
fi

if [[ "$DRY_RUN" -eq 0 && ! -x ./gradlew ]]; then
    chmod +x ./gradlew
fi

run_cmd ./gradlew assembleRelease "-Pps2xBootElf=${ELF_NAME}"

if [[ "$DRY_RUN" -eq 1 ]]; then
    printf '+ mkdir -p %s\n' "$OUT_DIR"
    printf '+ cp app/build/outputs/apk/release/*.apk %s\n' "$OUT_APK"
else
    shopt -s nullglob
    apks=(app/build/outputs/apk/release/*.apk)
    shopt -u nullglob
    if [[ ${#apks[@]} -eq 0 ]]; then
        echo "Error: no APK found under $ANDROID_DIR/app/build/outputs/apk/release/" >&2
        exit 1
    fi
    run_cmd mkdir -p "$OUT_DIR"
    run_cmd cp "${apks[0]}" "$OUT_APK"
fi

cat <<EOF
Next steps (connect your Android device and push your own dumped game files):
  adb install "$OUT_APK"
  adb shell mkdir -p $DEVICE_FILES_DIR
  adb push "<path/to/game_dir>/." $DEVICE_FILES_DIR/
EOF
