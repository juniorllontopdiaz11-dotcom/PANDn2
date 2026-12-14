# ps2-android

Generic wrapper scripts to configure and package any PlayStation 2 game for Android ARM64 using [PS2Recomp](https://github.com/ran-j/PS2Recomp) (`com.ps2x.runner`), without duplicating PS2Recomp code.

## Requirements

- [PS2Recomp](https://github.com/ran-j/PS2Recomp) cloned with submodules (`git clone --recurse-submodules`)
- JDK 17 (and Gradle 8.7+ if `android/gradlew` is not yet generated)
- Android SDK 34 + NDK (and CMake 3.22.1 from the SDK)
- Ghidra (with Emotion Engine plugin and `ExportPS2Functions.java`)

## Steps

1. **Use your own copy**: Dump the ELF and game files from your own PS2 disc. Never share games, ISOs, or BIOS files.
2. **Ghidra export**: Open your ELF in Ghidra and run `ps2xRecomp/tools/ghidra/ExportPS2Functions.java` to export the function CSV/TOML map.
3. **Generate config**:
   `python3 ps2-android/new_config.py --elf path/to/SLUS_215.03 --out build/mygame --ghidra-csv path/to/functions.csv`
4. **Recompile to C++**: Run `./ps2_recomp build/mygame/config.toml` from your PS2Recomp build. Put the generated sources where PS2Recomp's `android/README.md` and its CMake runner expect them before step 5.
5. **Build Android APK**:
   `bash ps2-android/port.sh --ps2recomp path/to/PS2Recomp --elf SLUS_215.03`
   (Outputs `ps2-android/out/SLUS_215.03.apk`; pass `--dry-run` to print commands without executing.)
6. **Deploy with adb**:
   - `adb install ps2-android/out/SLUS_215.03.apk`
   - `adb shell mkdir -p /storage/emulated/0/Android/data/com.ps2x.runner/files`
   - `adb push path/to/game/. /storage/emulated/0/Android/data/com.ps2x.runner/files/`

## Credits & License

These wrapper scripts are part of PANDn2 (MIT). Static recompilation and the official Android runner (`com.ps2x.runner`) belong to **PS2Recomp** by **ran-j**, licensed under **GPL-3.0**.

## Similar projects

- https://github.com/ran-j/PS2Recomp
- https://github.com/Xshinchan666/ps2recomp-android-native
- https://github.com/KushagraSingh78/MSAEPS2RecompAndroid
- https://github.com/Ptraaah/godhand-recompiled-android
- https://github.com/HenryKun55/celosia
- https://github.com/hkmodd/ps2-recomp-Agent-SKILL
