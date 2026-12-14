# PANDn2

> **Emotion Engine games, recompiled for your phone. The playbook.**

Ever wondered how people get full PlayStation 2 games running **natively** on an Android phone, at 60 fps, with no emulator in sight? This repo is the playbook.

We read the best open-source PlayStation 2 recompilation projects line by line and distilled what actually matters into one map you can follow:

- How MIPS R5900 + MMI + VU0 become C++ (SIMD mapped to NEON)
- How the IOP side runs: interpreter plus HLE fallback
- Why VU1 and GS are the real bottlenecks, and how projects attack them
- Android input, rendering and packaging

Every claim is cited to `file:line` in the upstream project, so you can check it yourself instead of trusting a blog post.

**Who is this for?** Porters, emulator devs, reverse engineers, handheld/retro fans (Retroid, AYN Odin, Ayaneo...), and anyone curious about how static recompilation really works.

Star it if it saves you a week of reading. PRs with corrections and new findings are welcome.

*ES: El mapa abierto para portar juegos de PlayStation 2 a Android ARM64 de forma nativa, sin emulador. Sin archivos de juegos ni claves: solo la lógica, citada línea por línea.*

## Contents

- [LOGICA.md](LOGICA.md): MIPS R5900/MMI/VU0 lifting to C++, IOP interpreter + HLE, VU1/GS bottlenecks, Android input and rendering.

- [ps2-android/](ps2-android/): **tool** to take any PS2 game to Android with PS2Recomp's official Android runner: `new_config.py` writes the recompiler config, `port.sh` builds the APK. Untested on a real game so far; bring your own dumped ELF.

We have not shipped a PS2 port of our own yet. Our open code lives in the sister repos: [PANDnV](https://github.com/juniorllontopdiaz11-dotcom/PANDnV) (PS Vita, Toukiden 2 at 60 fps), [PANDn3](https://github.com/juniorllontopdiaz11-dotcom/PANDn3) (PS3 port code), [Mitch1](https://github.com/juniorllontopdiaz11-dotcom/Mitch1) (Switch patches and tools). All of it was built by one person leading a crew of cheap/free AI models: [PANDnCrew](https://github.com/juniorllontopdiaz11-dotcom/PANDnCrew).

Paths like `ref/<project>/file:line` point to the upstream repositories listed below (clone them under `ref/` to follow each citation).

## Sources (credit to their authors)

- PS2Recomp: https://github.com/ran-j/PS2Recomp
- celosia: https://github.com/HenryKun55/celosia
- ps2-recomp-Agent-SKILL: https://github.com/hkmodd/ps2-recomp-Agent-SKILL
- ShadowOfTheColossusPC: https://github.com/GenissonEmilio/ShadowOfTheColossusPC

## Rules

- This repo contains **no** game binaries, assets, keys, saves or SDK files, and never will. Bring your own legally dumped copy.
- Each upstream project keeps its own license; this repo only describes and cites them.

## License

MIT (see `LICENSE`). Contributions welcome: corrections, new findings, translations.
