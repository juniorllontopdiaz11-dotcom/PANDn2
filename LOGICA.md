# Destilación de Lógica Reutilizable para Ports PS2 por Recompilación Estática (`TAG: PS2_base_1214`)

## Síntesis de Hipótesis Verificadas

- **H1 (Confirmada — Arquitectura CPU/Runtime/GPU):**
  El levantamiento estático reutilizable traduce instrucciones MIPS R5900, extensiones MMI de 128 bits
  y VU0 macro a C++20 literal mapeando SIMD hacia ARM64 mediante `sse2neon`
  (`ref/PS2Recomp/README.md:33`, `ref/PS2Recomp/CMakeLists.txt:45`), mientras ejecuta módulos IOP
  originales sobre un intérprete R3000A con fallback HLE (`ref/PS2Recomp/README.md:15`). Sin embargo,
  superar el cuello de botella de VU1 y GS de `PS2Recomp` base (`ref/PS2Recomp/README.md:193`) exige
  corrutinas nativas en ensamblador (`ref/celosia/PS2Recomp/ps2xRuntime/src/lib/Kernel/HostCo.cpp:48`),
  recompilación AOT de microcódigo VU1 (`ref/celosia/docs/vu1_fast_recompiler.md:16`) y un backend
  gráfico acelerado por hardware (`ref/celosia/PS2Recomp/ps2xRuntime/src/lib/gs/gs_hw_backend.cpp:1`).
- **H2 (Confirmada — Empaquetado Android ARM64 y descarte de dependencia de Turnip):**
  El port Android ARM64 evita distribuir binarios o activos del juego empaquetando un puente JNI mínimo
  basado en `dlopen` (`ref/ShadowOfTheColossusPC/PS2Recomp/android/app/src/main/cpp/bootstrap.cpp:20`),
  archivos estáticos precompilados del runtime (`ref/ShadowOfTheColossusPC/tools/android/kit/CMakeLists.txt:24`)
  y un kit local con Clang/LLD Bionic ARM64, CPython y `ps2_recomp` que compila en el propio teléfono
  (`ref/ShadowOfTheColossusPC/docs/ANDROID-VALIDATION.md:6`). Se **descarta** la necesidad de drivers
  custom Mesa Turnip porque el motor opera de serie sobre OpenGL ES 3.0 con el driver Qualcomm Adreno
  del sistema y mantiene Vulkan como vía experimental bloqueada por flag
  (`ref/ShadowOfTheColossusPC/docs/ANDROID-VALIDATION.md:49`,
  `ref/ShadowOfTheColossusPC/PS2Recomp/android/app/src/androidTest/java/com/genisson/sotc/GameOptionsInstrumentation.java:24`).
- **H3 (Confirmada — Estrategia de repositorio base):**
  `PS2Recomp` ofrece el pipeline limpio agnóstico al juego (`ref/PS2Recomp/README.md:12`), mientras que
  `ShadowOfTheColossusPC` (derivado de `celosia`, `ref/ShadowOfTheColossusPC/README.md:8`) aporta el
  runtime maduro multiplataforma y el kit Android ARM64 (`ref/ShadowOfTheColossusPC/tools/android/kit/CMakeLists.txt:20`),
  pero su `native_renderer` lee estructuras internas de modelos propias de Team Ico
  (`ref/celosia/docs/native_renderer_map.md:15`). Por ello, la base óptima para un juego nuevo combina
  `PS2Recomp` con los subsistemas genéricos de `ShadowOfTheColossusPC` y `celosia` (`ref/celosia/README.md:617`).

---

## 1. Cómo se levanta el binario (formato ejecutable, lifter, CPU guest -> C++)

### 1.1 Formato ejecutable: ELF estático vs módulos dinámicos relocalizables (XFF2 / overlays)
- **Parseo ELF del Emotion Engine (EE):**
  `ps2xRecomp` analiza ejecutables ELF mediante `ELFIO` y `libdwarf`, extrayendo segmentos `PT_LOAD`,
  secciones, símbolos y relocalizaciones (`ref/PS2Recomp/README.md:28`,
  `ref/PS2Recomp/ps2xRecomp/src/lib/elf_parser.cpp:21`, `ref/PS2Recomp/ps2xRecomp/src/lib/elf_parser.cpp:49`).
- **Recuperación de funciones en juegos comerciales sin símbolos:**
  `ps2xAnalyzer` escanea el binario y compara firmas de relocalización contra una base embebida de
  símbolos del SDK de Sony (`sce_symbol_scanner`) para generar el archivo TOML
  (`ref/PS2Recomp/ps2xAnalyzer/src/analyzer_main.cpp:13`, `ref/PS2Recomp/ps2xAnalyzer/src/sce_symbol_scanner.cpp:2`).
  Para binarios retail stripped, el flujo preferido exporta funciones y mapa CSV desde Ghidra con
  `ExportPS2Functions.java` (`ref/PS2Recomp/README.md:68`,
  `ref/PS2Recomp/ps2xRecomp/tools/ghidra/ExportPS2Functions.java:33`).
- **Bootstrap por etapas de módulos cargados en caliente:**
  Juegos complejos solo incluyen un ELF de arranque mínimo y enlazan módulos dinámicos en RAM; en
  `celosia` y `ShadowOfTheColossusPC` el motor carga tres módulos `xff2` (`KERNEL`, `MANAGER`, `GAMECORE`)
  con relocalizaciones MIPS (`R_MIPS_26`, `R_MIPS_HI16`, `R_MIPS_LO16`)
  (`ref/celosia/README.md:138`, `ref/celosia/tools/xff.py:9`, `ref/celosia/tools/xff.py:60`).
- **Captura en RAM y fusión en ELF unificado:**
  Al saltar a código aún no recompilado, `PS2X_DUMP_RAM_ON_MISSING` vuelca los 32 MB de RAM guest con
  las secciones ya ubicadas y resueltas (`ref/celosia/README.md:148`,
  `ref/ShadowOfTheColossusPC/docs/ANDROID-VALIDATION.md:52`). Luego `tools/modimage.py` recorta el
  módulo y `tools/build_elf.py` fusiona arranque y módulos en un ELF sintético único junto con la lista
  de instrucciones parcheadas `dynamic_imm.txt` (`ref/celosia/README.md:150`, `ref/celosia/README.md:151`).
- **Inmediatos dinámicos reescritos por el linker guest:**
  El recompilador extendido de `celosia` lee la ruta `dynamic_immediates` del TOML
  (`ref/celosia/PS2Recomp/ps2xRecomp/src/lib/config_manager.cpp:42`,
  `ref/celosia/PS2Recomp/ps2xRecomp/src/lib/ps2_recompiler.cpp:1026`) y en esas direcciones decodifica
  el inmediato desde `rdram` en tiempo de ejecución en vez de emitir constantes fijas
  (`ref/celosia/README.md:153`, `ref/celosia/PS2Recomp/ps2xRecomp/src/lib/instruction_translator.cpp:133`).

### 1.2 Lifter y traducción CPU guest (R5900 + MMI + COP1 + VU0/VU1) -> C++
| Unidad PS2 | Estrategia de traducción C++ | Adaptación ARM64 / Optimización | Evidencia |
| --- | --- | --- | --- |
| EE R5900 (64 bits) | Traducción literal instrucción a instrucción (`ADD32`, saltos, delay slots sintéticos) | Compilación C++20 nativa con `-O2`/`-O3` | `ref/PS2Recomp/README.md:33`, `ref/PS2Recomp/ps2xRecomp/src/lib/function_emitter.cpp:18` |
| MMI 128 bits / VU0 macro | `mmi_translator` y `vu_translator` sobre intrínsecos SSE4.1 (`__m128i`) | Traducción a NEON vía `sse2neon` v1.9.1 y `-march=armv8-a+fp+simd` | `ref/PS2Recomp/ps2xRecomp/src/lib/code_generator.cpp:10`, `ref/PS2Recomp/CMakeLists.txt:68` |
| COP0 / COP1 (FPU) | `cop0_translator` y `fpu_translator` (con parches opcionales `patch_cop0`) | Operaciones float nativas y helpers de no-IEEE | `ref/PS2Recomp/ps2xRecomp/src/lib/code_generator.cpp:8`, `ref/PS2Recomp/README.md:97` |
| VU1 microcódigo | Intérprete en `PS2Recomp`; recompilador AOT por hash FNV-1a en `celosia` | Resuelve estáticamente latencias FMAC/DIV/EFU (`vu1rec_<hash>.cpp`) | `ref/PS2Recomp/ps2xRuntime/src/lib/vu/ps2_vu1_core.cpp:1`, `ref/celosia/PS2Recomp/ps2xRuntime/src/lib/vu/ps2_vu1_rec.cpp:29` |
| Funciones críticas EE | Decompilación incremental manual a C++ legible (`SOTC_DECOMP_FUNCTION`) | Verificada bit a bit con `SOTC_DIFFTEST` (83,5% tiempo nativo en Vita) | `ref/celosia/docs/decomp.md:24`, `ref/celosia/README.md:210` |

- **ABI de las funciones generadas y control de flujo:**
  Cada función emitida recibe `(uint8_t* rdram, R5900Context* ctx, PS2Runtime* runtime)`
  (`ref/PS2Recomp/ps2xRecomp/src/lib/function_emitter.cpp:86`), incluye un `switch (ctx->pc)` inicial
  con `goto label_...` para puntos de entrada secundarios o reanudaciones
  (`ref/PS2Recomp/ps2xRecomp/src/lib/function_emitter.cpp:93`), auto-enlaza llamadas `J`/`JAL` cuyos
  símbolos de relocalización coinciden con stubs conocidos y usa `runtime->lookupFunction(0x...)` como
  respaldo dinámico (`ref/PS2Recomp/README.md:40`, `ref/PS2Recomp/README.md:42`).

---

## 2. Runtime y HLE (OS, syscalls, memoria, hilos)

### 2.1 Modelo de memoria guest (RDRAM, Scratchpad, alias sin caché y TLB)
- **Regiones principales y accesos de 8 a 128 bits:**
  `PS2Memory` reserva los 32 MB de RDRAM (`PS2_RAM_SIZE`) y los 16 KB de Scratchpad (`0x70000000`),
  exponiendo lecturas y escrituras escalares verificadas en rango y cargas/escrituras de 128 bits
  (`__m128i`) (`ref/PS2Recomp/ps2xRuntime/src/lib/ps2_memory.cpp:208`,
  `ref/PS2Recomp/ps2xRuntime/src/lib/ps2_memory.cpp:355`, `ref/PS2Recomp/ps2xRuntime/src/lib/ps2_memory.cpp:881`).
- **Traducción virtual -> física y MMIO:**
  `PS2Memory::translateAddress` detecta primero el Scratchpad (`ref/PS2Recomp/ps2xRuntime/src/lib/ps2_memory.cpp:590`),
  aplica `PS2_RAM_MASK` sobre los espejos sin caché `0x20000000-0x3FFFFFFF` (incluida la ventana
  acelerada UCAB en `0x30100000`) (`ref/PS2Recomp/ps2xRuntime/src/lib/ps2_memory.cpp:596`,
  `ref/PS2Recomp/ps2xRuntime/src/lib/ps2_memory.cpp:598`), resuelve `KSEG0`/`KSEG1` por mapeo directo
  (`ref/PS2Recomp/ps2xRuntime/src/lib/ps2_memory.cpp:604`) y consulta `m_tlbEntries` para `KSEG2`/`KSEG3`
  (`ref/PS2Recomp/ps2xRuntime/src/lib/ps2_memory.cpp:616`). Los registros privilegiados del GS e I/O
  DMA/VIF/GIF se desvían mediante `isGsPrivReg` e `isIoRegister`
  (`ref/PS2Recomp/ps2xRuntime/src/lib/ps2_memory.cpp:39`, `ref/PS2Recomp/ps2xRuntime/src/lib/ps2_memory.cpp:44`).

### 2.2 Syscalls del kernel EE, stubs del SDK, planificador y corrutinas `HostCo`
- **Despacho numérico de `SYSCALL` y overrides:**
  `SYSCALL` llama a `runtime->handleSyscall(...)` con el inmediato codificado y cae en `$v1` si es
  necesario (`ref/PS2Recomp/README.md:44`, `ref/PS2Recomp/README.md:45`). `dispatchNumericSyscall`
  consulta primero `dispatchSyscallOverride` y luego despacha servicios del kernel EE (`ResetEE`,
  `GsSetCrt`, `ExitThread`, handlers `INTC`/`DMAC`, hilos, semáforos, event flags y RPC)
  (`ref/PS2Recomp/ps2xRuntime/src/lib/Kernel/Syscalls/Dispatcher.cpp:9`,
  `ref/PS2Recomp/ps2xRuntime/src/lib/Kernel/Syscalls/Dispatcher.cpp:16`,
  `ref/PS2Recomp/ps2xRuntime/src/lib/Kernel/Syscalls/Dispatcher.cpp:26`).
- **Stubs HLE de librerías SCE:**
  Funciones de usuario (`sceCd*`, `libpad`, `libmc`/`libmc2`, `IPU`, `MPEG`, `libc`) se enlazan por
  nombre en `stubs` o por dirección `handler@0xADDRESS` en binarios sin símbolos, disponiendo de
  retornos rápidos `ret0`, `ret1` y `reta0` para triaje (`ref/PS2Recomp/README.md:37`,
  `ref/PS2Recomp/README.md:38`, `ref/PS2Recomp/README.md:39`).
- **Planificador EE (`EeScheduler`) + corrutinas nativas (`HostCo`):**
  `EeScheduler` gestiona prioridades, estados `DORMANT`/`WAIT`, semáforos, event flags, ticks de alarma
  de 64 us y periodos VBlank de 16 667 us (`ref/PS2Recomp/ps2xRuntime/src/lib/Kernel/EeScheduler.cpp:22`,
  `ref/PS2Recomp/ps2xRuntime/src/lib/Kernel/EeScheduler.cpp:35`,
  `ref/PS2Recomp/ps2xRuntime/src/lib/Kernel/EeScheduler.cpp:37`). En `celosia` y `ShadowOfTheColossusPC`,
  `HostCo.cpp` implementa cambio de pila en ensamblador (`ps2HostCoSwitch`) para ARM32, ARM64
  (`__aarch64__`) y x86_64, evitando el coste y errores de desenrollar la pila C++ cuando un hilo guest
  cede la CPU en medio de llamadas anidadas (`ref/celosia/PS2Recomp/ps2xRuntime/src/lib/Kernel/HostCo.cpp:21`,
  `ref/celosia/PS2Recomp/ps2xRuntime/src/lib/Kernel/HostCo.cpp:48`, `ref/celosia/README.md:625`).
- **Subsistema híbrido IOP (`ps2xIOP`):**
  Un intérprete R3000A (`iop_cpu`, `iop_kernel`, `iop_memory`, `iop_module_loader`, `iop_rpc`) ejecuta
  los módulos `.IRX` originales del juego y resuelve sus imports de sistema (`cdvd`, `ioman`, `intrman`,
  `loadcore`, `sysmem`, `timrman`, `vblank`, `sysclib`) con servicios HLE en el host
  (`ref/PS2Recomp/README.md:15`, `ref/PS2Recomp/ps2xIOP/src/emulator/iop_emulator.cpp:2`,
  `ref/PS2Recomp/ps2xIOP/src/emulator/iop_emulator.cpp:12`).

---

## 3. GPU original -> Vulkan y OpenGL/GLES (shaders, caché)

### 3.1 Evolución desde GS por software hasta `native_renderer` multi-API
1. **GS por CPU (`PS2Recomp` upstream):**
   Implementa `ps2_gif_arbiter`, `ps2_gs_memory`, `gs_frontend` y `gs_cpu_backend` (con rutas NEON
   puntuales `#if defined(__ARM_NEON)`), pero es demasiado lento para 3D pesado
   (`ref/PS2Recomp/README.md:193`, `ref/PS2Recomp/ps2xRuntime/src/lib/gs/gs_cpu_backend.cpp:15`).
2. **GS acelerado por hardware y asíncrono (`gs_hw_backend` / `gs_async_backend`):**
   Añadido en `celosia` y mantenido en `ShadowOfTheColossusPC` sobre OpenGL 3.3, VitaGL (shaders Cg con
   mutex compartido) y Metal (`gs_metal_raster.mm`), usado como fallback de fidelidad (p. ej. modo de
   compatibilidad PAL o comparación A/B en vivo con `F9` y `SOTC_NATIVE=2`)
   (`ref/celosia/README.md:108`, `ref/celosia/PS2Recomp/ps2xRuntime/src/lib/gs/gs_hw_backend.cpp:25`,
   `ref/celosia/PS2Recomp/ps2xRuntime/src/lib/gs/gs_hw_backend.cpp:31`,
   `ref/ShadowOfTheColossusPC/docs/PAL-SUPPORT.md:19`).
3. **Renderizador nativo (`native_renderer`) sin emulación VIF/VU1/GIF/GS:**
   Lee directamente de RAM las listas de capas (`iosDlPushLayer`) y cabeceras de modelos/materiales del
   juego y dibuja sobre Metal (`native_renderer_metal.mm`), OpenGL 3.3 / OpenGL ES 3.0
   (`native_renderer_gl.cpp`) o Vulkan 1.0 (`vk_backend.cpp`)
   (`ref/celosia/docs/STATUS.md:12`, `ref/celosia/docs/native_renderer_map.md:4`,
   `ref/celosia/docs/native_renderer_map.md:10`,
   `ref/ShadowOfTheColossusPC/PS2Recomp/ps2xRuntime/src/lib/native/native_renderer_gl.cpp:23`,
   `ref/ShadowOfTheColossusPC/PS2Recomp/ps2xRuntime/src/lib/native/vulkan/vk_backend.cpp:1`).

### 3.2 Gestión de shaders y cachés (SPIR-V embebido, pipelines, texturas CLUT)
- **Precompilación offline a SPIR-V (`embed_spirv.py`):**
  Los shaders Vulkan (`geometry.vert` rígido y `-DGPU_SKINNING`, `geometry.frag`, `shadow.vert/frag`,
  `effects.vert/frag`) se compilan en build-time con `glslc` del NDK para `vulkan1.0`, se validan con
  `spirv-val` y se incrustan como `constexpr uint32_t[]` en cabeceras C++, eliminando compilación GLSL
  en tiempo de ejecución (`ref/ShadowOfTheColossusPC/PS2Recomp/ps2xRuntime/src/lib/native/vulkan/shaders/embed_spirv.py:12`,
  `ref/ShadowOfTheColossusPC/PS2Recomp/ps2xRuntime/src/lib/native/vulkan/shaders/embed_spirv.py:16`,
  `ref/ShadowOfTheColossusPC/PS2Recomp/ps2xRuntime/src/lib/native/vulkan/shaders/embed_spirv.py:31`).
- **Pre-creación de `VkPipeline` y worker de renderizado:**
  `vk_backend.cpp` preconstruye en `createPipelines()` las tablas `m_pipelines` y `m_skinnedPipelines`
  para cada combinación de blending y depth, además de `m_depthPipeline`, `m_shadowPipeline` y
  `m_skinnedDepthPipeline`, con soporte de hilo dedicado `vk_desktop_render_worker.h`
  (`ref/ShadowOfTheColossusPC/PS2Recomp/ps2xRuntime/src/lib/native/vulkan/vk_backend.cpp:20`,
  `ref/ShadowOfTheColossusPC/PS2Recomp/ps2xRuntime/src/lib/native/vulkan/vk_backend.cpp:589`,
  `ref/ShadowOfTheColossusPC/PS2Recomp/ps2xRuntime/src/lib/native/vulkan/vk_backend.cpp:591`).
- **Shaders GLES 3.0, slots EGL compartidos y post-proceso GLSL 330:**
  En móvil se emplean seis pares de shaders GLES validados en Adreno 810 y sincronización de frames EGL
  por slots reutilizables (`shared_presentation_slot.h`)
  (`ref/ShadowOfTheColossusPC/docs/ANDROID-VALIDATION.md:20`,
  `ref/ShadowOfTheColossusPC/docs/ANDROID-VALIDATION.md:21`,
  `ref/ShadowOfTheColossusPC/PS2Recomp/ps2xRuntime/src/lib/native/shared_presentation_slot.h:6`).
  En escritorio se admiten fragment shaders GLSL 330 personalizados de hasta 256 KiB con fallback
  automático si el driver rechaza la compilación (`ref/ShadowOfTheColossusPC/docs/SHADERS.md:3`,
  `ref/ShadowOfTheColossusPC/docs/SHADERS.md:11`).
- **Caché de texturas por contenido, paletas animadas y expiración:**
  Las texturas indexadas CLUT de 4/8 bits y RGBA de 32 bits se decodifican una vez y se cachean por
  hash verificando la paleta animada completa para evitar colores o alfas rancios; los recursos de
  `DrawCache` sin uso durante 30 s se purgan para contener la huella de RAM/VRAM
  (`ref/celosia/docs/STATUS.md:40`, `ref/celosia/docs/STATUS.md:235`,
  `ref/ShadowOfTheColossusPC/README.md:459`,
  `ref/ShadowOfTheColossusPC/PS2Recomp/ps2xRuntime/src/lib/native/native_renderer_gl.cpp:1147`).

---

## 4. Audio, input y sistema de archivos

- **Audio (SPU2 de 48 voces, VAG ADPCM, AAudio y vídeo MPEG-2):**
  `iop_spu2.cpp` emula los registros y dos núcleos del SPU2 (voces ADPCM, ADSR, mezcla `VMIX`/`MMIX`,
  IRQs y reverb), apoyado en `ps2_audio_vag.cpp` y salida PCM host en `ps2_audio.cpp` sobre raylib
  (`ref/PS2Recomp/ps2xIOP/src/emulator/core/iop_spu2.cpp:14`,
  `ref/PS2Recomp/ps2xIOP/src/emulator/core/iop_spu2.cpp:29`, `ref/celosia/README.md:25`,
  `ref/celosia/PS2Recomp/ps2xRuntime/src/lib/ps2_audio.cpp:9`). En Android ARM64 se corrige el ciclo de
  vida AAudio en raylib 5.5 deteniendo el dispositivo antes de destruir su mutex
  (`ref/ShadowOfTheColossusPC/docs/ANDROID-VALIDATION.md:117`) y se enlaza FFmpeg 7.1.5 estático PIC
  ARM64 para decodificar vídeo MPEG-2 (`ref/ShadowOfTheColossusPC/docs/ANDROID-VALIDATION.md:57`).
- **Input (DualShock 2 SIO2, gamepad/teclado y controles táctiles Android):**
  `ps2_pad.cpp` empaqueta el protocolo DualShock 2 de 32 bytes (marcador analógico `0x73`, sticks
  centrados en `0x80`, botones activos en bajo `0xFFFF`) (`ref/PS2Recomp/ps2xRuntime/src/lib/ps2_pad.cpp:7`,
  `ref/PS2Recomp/ps2xRuntime/src/lib/ps2_pad.cpp:35`). `ShadowOfTheColossusPC` añade cámara/controles
  de escritorio (`desktop_input.cpp`) y en Android botones multitáctiles reconfigurables, cámara swipe y
  puente JNI sin bloqueo (`PadInputLatch` en `ps2_android_runtime.cpp`)
  (`ref/ShadowOfTheColossusPC/README.md:24`,
  `ref/ShadowOfTheColossusPC/PS2Recomp/ps2xRuntime/src/lib/ps2_android_runtime.cpp:34`).
- **Archivos, VFS (`rom0:`/`cdrom0:`/`host0:`) y Memory Card (`libmc2`):**
  `PS2Vfs::open` monta `rom0:` sobre `PS2RomDevice` en memoria y redirige los demás dispositivos a rutas
  del host (`ref/PS2Recomp/ps2xRuntime/src/lib/ps2_vfs.cpp:157`,
  `ref/PS2Recomp/ps2xRuntime/src/lib/ps2_vfs.cpp:164`), mientras los lectores CDVD sirven sectores desde
  los contenedores extraídos del disco del usuario (`ref/ShadowOfTheColossusPC/docs/PAL-SUPPORT.md:9`).
  `MemoryCard2.cpp` implementa la capa de páginas `_sceMcCore*` (16 384 páginas de 512 + 16 bytes ECC =
  8 MB) permitiendo que el sistema de archivos FAT de `libmc2` corra intacto en el EE con compatibilidad
  directa con tarjetas crudas de PCSX2 (`ref/celosia/PS2Recomp/ps2xRuntime/src/lib/Kernel/Stubs/MemoryCard2.cpp:3`,
  `ref/celosia/PS2Recomp/ps2xRuntime/src/lib/Kernel/Stubs/MemoryCard2.cpp:9`,
  `ref/celosia/PS2Recomp/ps2xRuntime/src/lib/Kernel/Stubs/MemoryCard2.cpp:23`).

---

## 5. Empaquetado para Android ARM64 (paquete móvil, rendimiento, drivers Turnip)

### 5.1 Arquitectura de empaquetado sin ROM y compilación ARM64 dentro del dispositivo
- **Contraste entre `PS2Recomp` base y `ShadowOfTheColossusPC`:**
  `PS2Recomp` upstream deshabilita el recompilador cuando `ANDROID` está definido y solo provee un
  `NativeActivity` mínimo con `android:hasCode="false"` (`ref/PS2Recomp/CMakeLists.txt:22`,
  `ref/PS2Recomp/android/app/src/main/AndroidManifest.xml:6`). En cambio, `ShadowOfTheColossusPC`
  empaqueta una aplicación Android ARM64 completa (`API 28` mínimo, NDK `28.2.13676358`, alineación ZIP
  y ELF de **16 KiB**, firma v2) libre de datos del juego (`ref/ShadowOfTheColossusPC/docs/ANDROID-VALIDATION.md:14`,
  `ref/ShadowOfTheColossusPC/docs/ANDROID-VALIDATION.md:49`,
  `ref/ShadowOfTheColossusPC/docs/ANDROID-VALIDATION.md:71`).
- **Cargador dinámico `SotcBootstrap` + kit `sotc_android_kit`:**
  La librería JNI `libSotcBootstrap.so` solo enlaza `libdl` y adjunta en caliente el runner generado
  mediante `dlopen(filename, RTLD_NOW | RTLD_LOCAL)` resolviendo símbolos JNI como `nativeConfigure`,
  `nativeSetInput` y `nativeSetWidescreen` (`ref/ShadowOfTheColossusPC/PS2Recomp/android/app/src/main/cpp/CMakeLists.txt:4`,
  `ref/ShadowOfTheColossusPC/PS2Recomp/android/app/src/main/cpp/bootstrap.cpp:20`,
  `ref/ShadowOfTheColossusPC/PS2Recomp/android/app/src/main/cpp/bootstrap.cpp:36`). El target
  `sotc_android_kit` empaqueta archivos estáticos no-LTO (`libbase.a`, `libps2_runtime.a`,
  `libps2_iop.a`, `libraylib.a`), cabeceras (`sse2neon.h`, `raylib.h`), `libSotcRecompile.so`
  (`ps2_recomp`), `libSotcPrepare.so`, CPython y Clang/LLD Bionic ARM64
  (`ref/ShadowOfTheColossusPC/tools/android/kit/CMakeLists.txt:6`,
  `ref/ShadowOfTheColossusPC/tools/android/kit/CMakeLists.txt:22`,
  `ref/ShadowOfTheColossusPC/tools/android/kit/CMakeLists.txt:25`,
  `ref/ShadowOfTheColossusPC/docs/ANDROID-VALIDATION.md:6`).
- **Compilación paralela on-device y caché de objetos:**
  `OnDevicePreparation` extrae el disco del usuario (19 archivos en 47 s), ejecuta el bootstrap de
  captura (41 389 palabras relocalizadas, 9 024 funciones), compila en el teléfono con Clang
  `aarch64-linux-android28 -O2` y PCH compartido (en pruebas aisladas sobre 256 funciones de `MANAGER`:
  **38,349 s** con 4 workers/lote 64 frente a **78,454 s** con 2 workers/lote 8), enlaza
  `libps2EntryRunner.so` en modo solo lectura y reutiliza objetos ya compilados si el usuario cancela
  (`ref/ShadowOfTheColossusPC/PS2Recomp/android/app/src/main/java/com/genisson/sotc/OnDevicePreparation.java:37`,
  `ref/ShadowOfTheColossusPC/docs/ANDROID-VALIDATION.md:24`,
  `ref/ShadowOfTheColossusPC/docs/ANDROID-VALIDATION.md:54`,
  `ref/ShadowOfTheColossusPC/docs/ANDROID-VALIDATION.md:67`,
  `ref/ShadowOfTheColossusPC/docs/android-compile-benchmark-2026-11-27.json:7`,
  `ref/ShadowOfTheColossusPC/docs/android-compile-benchmark-2026-11-27.json:10`,
  `ref/ShadowOfTheColossusPC/docs/android-compile-benchmark-2026-11-27.json:18`).

### 5.2 Rendimiento medido en ARM64 y papel de drivers Turnip
| Escenario medido (Adreno 810, Android 16, 2772x1280) | FPS publicados | Tiempos medidos | Subidas / Memoria | Fuente citada |
| --- | --- | --- | --- | --- |
| Altar inicial — GLES síncrono sin reuso de texturas | 21,6 fps mediana (20,6–23,0) | `handoff_ms` 25,16–26,30 ms (`render_ms` ~25,0 ms) | 300 subidas / 0 reusos | `ref/ShadowOfTheColossusPC/docs/ANDROID-VALIDATION.md:101`, `ref/ShadowOfTheColossusPC/docs/android-benchmark-2026-11-23.json:27` |
| Altar inicial — GLES paralelo + reuso de texturas | 34,0 fps mediana (33,4–36,4; +57%) | `handoff_ms` 8,56–8,98 ms (`readback_ms` ~18,0 ms) | 167–182 subidas; ~328 MiB PSS | `ref/ShadowOfTheColossusPC/docs/ANDROID-VALIDATION.md:102`, `ref/ShadowOfTheColossusPC/docs/android-benchmark-2026-11-23.json:103` |
| Apertura / pre-corredor — diagnóstico OpenGL ES | 59,2 fps pico / 41,55 fps mediana | Intervalo p95: 39,95 ms; p99: 61,72 ms | Presentación host ~60 Hz | `ref/ShadowOfTheColossusPC/docs/VULKAN-BENCHMARK.md:58`, `ref/ShadowOfTheColossusPC/docs/ANDROID-VALIDATION.md:107` |

- **Sin dependencia de drivers Mesa Turnip:**
  La búsqueda exhaustiva en `docs/`, `src/` y `tools/` confirma **cero referencias** a `Turnip`,
  `freedreno` o cargadores de drivers custom. El port está diseñado para funcionar directamente sobre el
  **driver propietario Qualcomm Adreno del sistema** usando OpenGL ES 3.0 (`ref/ShadowOfTheColossusPC/README.md:23`,
  `ref/ShadowOfTheColossusPC/docs/ANDROID-VALIDATION.md:20`). La superficie Vulkan Android
  (`VK_KHR_android_surface` en `vk_surface_android.cpp`) apunta a Vulkan 1.0 base sin extensiones de
  escritorio que exijan Turnip y continúa bloqueada tras `BuildConfig.EXPERIMENTAL_VULKAN` mientras se
  cierra la brecha de rendimiento frente a OpenGL/GLES
  (`ref/ShadowOfTheColossusPC/PS2Recomp/ps2xRuntime/src/lib/native/vulkan/vk_surface_android.cpp:58`,
  `ref/ShadowOfTheColossusPC/PS2Recomp/android/app/src/androidTest/java/com/genisson/sotc/GameOptionsInstrumentation.java:24`,
  `ref/ShadowOfTheColossusPC/docs/VULKAN-BENCHMARK.md:65`,
  `ref/ShadowOfTheColossusPC/docs/VULKAN-BENCHMARK.md:91`).

---

## 6. Parches por juego (60 fps, resolución, relación de aspecto)

- **Hooks aislados por CRC32 (`Game Overrides`):**
  `PS2_REGISTER_GAME_OVERRIDE(name, elfName, entry, crc32, applyFn)` y `bindAddressHandler` en
  `game_overrides.cpp` registran reemplazos de funciones EE por dirección durante `loadELF`, aislando
  los parches de cada edición/región del runtime compartido (`ref/PS2Recomp/README.md:142`,
  `ref/PS2Recomp/README.md:147`, `ref/PS2Recomp/ps2xRuntime/src/lib/game_overrides.cpp:97`,
  `ref/PS2Recomp/ps2xRuntime/src/lib/game_overrides.cpp:109`).
- **60 fps reales, control de cadencia (30/20 fps, 50/60 Hz PAL) e interpolación 2x:**
  En juegos cuyo bucle avanza por VBlank cuando el frame termina a tiempo, eliminar la espera de EE/VU1
  desbloquea **60 fps nativos** (ej. M4 Pro a 1536x1344) (`ref/celosia/docs/STATUS.md:25`). Para GPUs o
  CPUs móviles ajustadas se implementan: tope de 30 fps en escenas 3D sin frenar cargas (`SOTC_CAP30` /
  `Tuning::frameCap30`), modo `Steady 20` con paso fijo de 50 ms (`SOTC_CAP20`), selector 50/60 Hz en
  edición PAL, recuperación de bloqueos de VSync (`OpenGlVsyncRecovery`) e interpolación 2x por
  estimación de movimiento en GLSL (`desktop_interpolation.h`) que duplica fluidez visual manteniendo la
  tasa original de simulación (`ref/celosia/README.md:77`, `ref/celosia/README.md:83`,
  `ref/ShadowOfTheColossusPC/README.md:298`, `ref/ShadowOfTheColossusPC/docs/PAL-SUPPORT.md:25`,
  `ref/ShadowOfTheColossusPC/PS2Recomp/ps2xRuntime/src/lib/desktop_frame_pacing.h:8`,
  `ref/ShadowOfTheColossusPC/PS2Recomp/ps2xRuntime/src/lib/desktop_frame_pacing.h:21`,
  `ref/ShadowOfTheColossusPC/PS2Recomp/ps2xRuntime/src/lib/desktop_interpolation.h:5`).
- **Escalado de resolución interna, perfiles LOD y AMD FSR 1:**
  `SOTC_RENDER_SCALE` multiplica la base `512x448` entre `0.5x` (`256x224`) y `4.0x` (`2048x1792`),
  combinado con perfiles que ajustan FXAA, anisotropía hasta 16x, distancia de LOD, resolución de
  reflexiones y escalado espacial **FSR 1** con nitidez RCAS (`ref/celosia/docs/STATUS.md:222`,
  `ref/ShadowOfTheColossusPC/PS2Recomp/ps2xRuntime/src/lib/native/native_renderer.cpp:313`,
  `ref/ShadowOfTheColossusPC/docs/SHADERS.md:28`, `ref/ShadowOfTheColossusPC/docs/SHADERS.md:32`,
  `ref/ShadowOfTheColossusPC/docs/SHADERS.md:43`, `ref/ShadowOfTheColossusPC/docs/SHADERS.md:72`).
- **Widescreen panorámico, Adaptive Fullscreen y sacrificios de CPU:**
  El port ofrece vista panorámica horizontal (`kScreenWidescreen`) en escritorio y **Adaptive fullscreen**
  en Android (`nativeSetWidescreen` / `activeWidescreenAspect`), abriendo campo de visión lateral sin
  estirar el HUD (`ref/ShadowOfTheColossusPC/README.md:25`, `ref/ShadowOfTheColossusPC/README.md:281`,
  `ref/ShadowOfTheColossusPC/PS2Recomp/android/app/src/main/cpp/bootstrap.cpp:40`,
  `ref/ShadowOfTheColossusPC/PS2Recomp/ps2xRuntime/src/lib/desktop_video.cpp:344`), además de recortes
  opcionales de partículas, colisión de cámara, distancia de dibujado y personajes lejanos a media tasa
  (`ref/celosia/README.md:67`, `ref/celosia/README.md:73`).

---

## 7. Pasos para portar un juego PS2 nuevo

1. **Extracción e inventario del disco:** Leer `SYSTEM.CNF`, identificar el ELF de arranque, los módulos
   `.IRX` del IOP y comprobar si existen overlays o módulos relocalizables en el disco
   (`ref/ShadowOfTheColossusPC/docs/PAL-SUPPORT.md:7`, `ref/celosia/README.md:137`).
2. **Análisis estático y mapa de funciones:** Analizar el ELF en Ghidra 11.4.2 con el plugin Emotion
   Engine y exportar TOML + CSV mediante `ExportPS2Functions.java` (o `ps2_analyzer` con firmas SCE)
   (`ref/PS2Recomp/README.md:67`, `ref/PS2Recomp/README.md:79`, `ref/ps2-recomp-Agent-SKILL/README.md:30`).
3. **Captura de overlays dinámicos (si aplica):** Ejecutar con `PS2X_DUMP_RAM_ON_MISSING`, extraer de
   RAM cada módulo cargado por el juego, anotar sitios relocalizados en `dynamic_immediates` y construir
   un ELF combinado (`ref/celosia/README.md:146`, `ref/celosia/README.md:151`,
   `ref/celosia/PS2Recomp/ps2xRecomp/src/lib/ps2_recompiler.cpp:1026`).
4. **Generación C++ y compilación inicial:** Correr `ps2_recomp config.toml` (usando `low_memory_mode` y
   workers paralelos; evitar listar directorios `runner/` con >30 000 archivos) y enlazar con
   `ps2xRuntime` + `ps2xIOP` (`ref/PS2Recomp/README.md:73`, `ref/PS2Recomp/README.md:94`,
   `ref/ps2-recomp-Agent-SKILL/README.md:60`).
5. **Triaje de arranque en frío y depuración diferencial A/B:** Resolver primero `function not found`,
   syscalls pendientes y montajes VFS/IRX; validar registros de 128 bits y RAM contra `PCSX2-MCP`
   documentando avances en `PS2_PROJECT_STATE.md` (`ref/PS2Recomp/README.md:157`,
   `ref/PS2Recomp/README.md:158`, `ref/ps2-recomp-Agent-SKILL/README.md:17`,
   `ref/ps2-recomp-Agent-SKILL/README.md:35`).
6. **Aceleración GS y microcódigo VU1 AOT:** Levantar imagen primero con `gs_hw_backend` /
   `gs_async_backend`, capturar microprogramas VU1 para recompilarlos AOT (`ps2_vu1_rec.cpp`) y solo
   construir un `native_renderer` específico si se requiere escalado HD/60 fps de alto nivel
   (`ref/celosia/README.md:157`, `ref/celosia/PS2Recomp/ps2xRuntime/src/lib/gs/gs_hw_backend.cpp:1`,
   `ref/celosia/PS2Recomp/ps2xRuntime/src/lib/vu/ps2_vu1_rec.cpp:29`).
7. **Parches en `Game Overrides` y decompilación selectiva:** Encapsular hooks de 60 fps, widescreen y
   fixes en `PS2_REGISTER_GAME_OVERRIDE`; perfilar con `PS2X_PROFILE` y reescribir en C++ nativo solo
   las funciones más costosas verificándolas con difftest (`ref/PS2Recomp/README.md:147`,
   `ref/celosia/docs/decomp.md:12`, `ref/celosia/docs/STATUS.md:205`).
8. **Empaquetado Android ARM64:** Activar `sse2neon`, alinear librerías ELF/ZIP a 16 KiB, enlazar
   FFmpeg/AAudio estáticos y reutilizar el esquema `SotcBootstrap` + kit on-device de compilación local
   (`ref/PS2Recomp/CMakeLists.txt:45`, `ref/ShadowOfTheColossusPC/docs/ANDROID-VALIDATION.md:49`,
   `ref/ShadowOfTheColossusPC/tools/android/kit/CMakeLists.txt:20`).

---

## 8. Qué repositorio conviene como base y por qué

| Repositorio | Lo mejor para reutilizar | Por qué NO usarlo solo tal cual | Rol en un port nuevo |
| --- | --- | --- | --- |
| `PS2Recomp` | Recompilador limpio, escáner SCE, `ps2xIOP`, `Game Overrides`, `sse2neon` (`ref/PS2Recomp/README.md:12`, `ref/PS2Recomp/CMakeLists.txt:45`). | GS solo por CPU, VU1 solo interpretado y Android sin launcher ni kit (`ref/PS2Recomp/README.md:193`, `ref/PS2Recomp/CMakeLists.txt:22`). | **Esqueleto limpio inicial** libre de lógica acoplada a un título. |
| `celosia` | `HostCo` ASM, soporte overlays/`dynamic_immediates`, VU1 AOT, SPU2, `libmc2`, `gs_hw_backend` (`ref/celosia/README.md:151`, `ref/celosia/README.md:617`). | Solo apunta a macOS (Metal) y PS Vita (vitaGL), sin Windows/Linux/Android (`ref/celosia/README.md:3`). | **Origen de mejoras core** de runtime, VU1 AOT y herramientas de decomp. |
| `ShadowOfTheColossusPC` | Une `celosia` + `PS2Recomp` con Windows, Linux y **Android ARM64 completo** (GLES 3.0, Vulkan SPIR-V, FSR 1, touch UI, kit Clang/LLD on-device) (`ref/ShadowOfTheColossusPC/README.md:8`, `ref/ShadowOfTheColossusPC/docs/ANDROID-VALIDATION.md:6`). | Su `native_renderer`, logros y layout de preparación están atados a estructuras internas de SotC (`ref/celosia/docs/native_renderer_map.md:15`, `ref/ShadowOfTheColossusPC/tools/android/kit/CMakeLists.txt:4`). | **Donante principal de runtime multiplataforma y stack Android ARM64**. |
| `ps2-recomp-Agent-SKILL` | Metodología autónoma Ghidra + PCSX2-MCP, `PS2_PROJECT_STATE.md` y circuit breakers (`ref/ps2-recomp-Agent-SKILL/README.md:17`, `ref/ps2-recomp-Agent-SKILL/README.md:34`). | No contiene recompilador ni runtime; solo referencia documental sin instalar a ciegas (`ref/ps2-recomp-Agent-SKILL/README.md:39`). | **Playbook de ingeniería inversa** durante la fase de bring-up. |

- **Recomendación concreta:** Usar **`PS2Recomp` como estructura limpia de proyecto** trasplantando el
  subárbol genérico `PS2Recomp/` y `tools/android/` desde **`ShadowOfTheColossusPC`** (que ya consolida
  las mejoras agnósticas de `celosia` pensadas para volver upstream, `ref/celosia/README.md:617`, junto
  con soporte Windows/Linux/Android ARM64, alineación 16 KiB, AAudio y kit Clang/LLD on-device,
  `ref/ShadowOfTheColossusPC/docs/ANDROID-VALIDATION.md:14`), podando `game/overrides/` y desactivando
  el `native_renderer` específico de Team Ico para arrancar sobre `gs_hw_backend`/`gs_async_backend`
  (`ref/celosia/PS2Recomp/ps2xRuntime/src/lib/gs/gs_hw_backend.cpp:1`).

### NO VERIFICADO
- **Archivos fuera de "Dónde mirar" (no explorados por regla de alcance):** `SKILL.md` y `resources/`
  dentro de `ps2-recomp-Agent-SKILL`, carpetas `game/` (`overrides/*.cpp` y archivos `.toml` de SotC),
  cabeceras en `include/` fuera de `src/` y scripts Gradle (`build.gradle`) de Android.
- **Métricas no registradas en logs citados:** FPS o ms del backend Vulkan experimental ejecutado en
  teléfonos físicos con drivers Mesa Turnip frente al driver Adreno stock
  (`ref/ShadowOfTheColossusPC/docs/VULKAN-BENCHMARK.md:65`), tiempo total en frío de preparación completa
  desde disco único en Android (`ref/ShadowOfTheColossusPC/docs/ANDROID-VALIDATION.md:26`,
  `ref/ShadowOfTheColossusPC/docs/android-compile-benchmark-2026-11-27.json:4`) y rendimiento en
  consola PS Vita física real (`ref/celosia/docs/STATUS.md:250`).
