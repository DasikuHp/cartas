# SYMBIONT

Deckbuilder roguelike — **Slay the Spire × Spore**. Cosechas **partes** de los enemigos que
derrotas y las injertas en tu criatura, que evoluciona (y cambia de forma) con cada injerto.
El mazo ES el cuerpo. Objetivo de diseño: que una buena estrategia simbiótica pueda **romper
el juego** — a propósito, no por accidente.

Motor: **Godot 4.3** (GDScript puro). Toda la lógica de juego vive en `src/core/` como clases
`RefCounted` sin nodos: se ejecuta y testea headless, sin abrir el editor.

## Estado honesto del proyecto

| | Estado |
|---|---|
| Lógica de combate (FSM, energía, intents visibles, cola de acciones R1–R6) | ✅ Implementada y testeada |
| Powers (fuerza, veneno, espinas, regeneración) con hooks deterministas | ✅ Implementada y testeada |
| Evolución: partes con nivel apilable, umbrales 3/5, keywords | ✅ Implementada y testeada |
| Harvest (cada enemigo suelta SU parte) + draft post-combate | ✅ Implementada y testeada |
| Run del acto 1 (encuentros, descanso, jefe) + save/load JSON | ✅ Implementada y testeada |
| Contenido: 19 cartas (3 simbiontes), 10 partes, 8 enemigos | ✅ En `data/*.json`, validado |
| Fusión (cap duro, plasma de élite/jefe, suelo verificado) + Simbionte(X) | ✅ Fase 2 bloque 1 — implementadas y testeadas (`fusion.gd`, `test_fusion*`, `test_symbiosis`) |
| Metamorfosis, legendaria duplicadora | 📋 Especificadas en `docs/GDD.md` §4 (contratos en T23/T24) — fase 3 |
| UI/escenas de Godot, juice, mapa visual | ⏳ Fase 2 (en el editor, requiere ojo humano) |
| Retratos/partes definitivos (Blender/Meshy) | ⏳ `assets/PENDING.md` |

La suite se ejecutó en verde con **Godot 4.3.stable headless oficial (77dcf97d8)** en el
entorno de desarrollo. Lo que NO está verificado: nada que requiera el editor (escenas,
anclajes de sprites, playtest visual) — eso se hace en el PC.

## Cómo verificar (en tu máquina)

```bash
# 1. Primera vez: generar el caché de clases (los class_name lo necesitan)
godot --headless --path . --import

# 2. Suite de tests (exit 0 = verde)
godot --headless --path . -s res://tests/run_tests.gd

# 3. Validador de datos (Node, sin dependencias)
node scripts/validate_data.mjs
```

En Windows con el zip oficial 4.3 mono, el ejecutable real está un nivel más adentro por la
extracción del zip:

```powershell
& "C:\Users\h\Desktop\godot2\Godot_v4.3-stable_mono_win64\Godot_v4.3-stable_mono_win64\Godot_v4.3-stable_mono_win64.exe" --headless --path . --import
& "C:\Users\h\Desktop\godot2\Godot_v4.3-stable_mono_win64\Godot_v4.3-stable_mono_win64\Godot_v4.3-stable_mono_win64.exe" --headless --path . -s res://tests/run_tests.gd
```

## Mapa del repo

- `docs/GDD.md` — diseño completo: las 6 mecánicas de evolución con reglas de borde, las
  reglas R1–R6 de la cola, el loop dopaminérgico de fase 2 y las bandas de balance.
- `docs/DECISIONS.md` — por qué el juego es así (registro del debate de diseño D1–D11).
- `docs/ART_DIRECTION.md` — paleta, outline, composición de la criatura por slots, tipografía.
- `data/*.json` — TODO el contenido (cartas/partes/enemigos/encuentros) es data, sin código.
- `src/core/` — lógica pura. Puntos de entrada: `RunState` (run) y `CombatEngine` (combate).
- `tests/` — 195 tests / 9786 asserts. `run_tests.gd` es el runner (sin dependencias).
  Incluye `test_partida_entera.gd`: juega actos COMPLETOS de los tres personajes
  con un mono determinista, para que un cuelgue del bucle largo salte aquí y no
  jugando.
- `assets/` — Kenney CC0 podado, iconos game-icons (CC BY 3.0), fuentes OFL, arte IA en
  `ai/`; atribuciones en `assets/CREDITS.md`, pendientes de Blender/Meshy en `assets/PENDING.md`.

## Fase 2 (siguiente sesión, en el editor)

Escenas y UI (el texto SIEMPRE renderizado por la UI con Cinzel/Alegreya, nunca incrustado en
imágenes), juice completo (GDD §7), mapa visual, y las mecánicas de fusión + Simbionte(X)
sobre los contratos ya testeados. La criatura se compone por slots con las partes del Monster
Builder Pack — verificar anclajes en el editor es la primera tarea pendiente.
