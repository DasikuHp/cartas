# ESTADO DEL PROYECTO — 29 jul 2026

Documento de traspaso. Lo que hay, dónde está, cómo se comprueba que sigue vivo, y
las trampas que ya han costado horas. **Léelo entero antes de tocar nada.**

Motor: **Godot 4.3-stable mono**, GDScript puro. Ejecutable en
`C:\Users\h\Desktop\godot2\Godot_v4.3-stable_mono_win64\Godot_v4.3-stable_mono_win64\`
(usa el `_console.exe` para ver la salida).

---

## 1. Las cinco comprobaciones

```powershell
$GD = "C:\Users\h\Desktop\godot2\Godot_v4.3-stable_mono_win64\Godot_v4.3-stable_mono_win64\Godot_v4.3-stable_mono_win64_console.exe"

node scripts/validate_data.mjs                              # datos en banda
node ~/.claude/skills/godot-rpg/scripts/validate_gdscript.mjs src/ tests/ scripts/
& $GD --headless --path . -s res://tests/run_tests.gd       # la suite
& $GD --path . -s res://scripts/cuelgue_probe.gd            # cuelgues conocidos
& $GD --path . -s res://scripts/canvas_probe.gd             # texto dentro de la carta
```

Último verde: **201 tests / 9821 asserts** · 98 `.gd` sin problemas · 85 cartas,
132 peldaños, 8 enemigos, 6 nodos en banda · 177 cartas medidas sin desbordar ·
arranque OK · cero cuelgues.

### ⚠ La suite puede decir VERDE y estar mintiendo

Un error de ejecución en GDScript (llamar a un método que ya no existe, leer una
clave renombrada) **no lanza excepción**: corta la función ahí mismo. Dos tests
llevaban semanas contándose como verdes sin ejecutar sus asserts. Por eso:

```powershell
& $GD --headless --path . -s res://tests/run_tests.gd 2>&1 | Select-String "SCRIPT ERROR"
```

Si eso imprime algo, hay tests muertos aunque ponga VERDE. Además el runner marca
como fallo cualquier test que no ejecute ni un solo assert.

---

## 2. Mapa del repositorio

```
E:\sym\cartas\
├── project.godot          config/features = "4.3". NO subir a 4.6 sin migrar.
├── scenes/main.tscn       la escena que arranca. Su ext_resource NO lleva uid=
│                          (Godot 4.3 no lo entiende y avisa en cada arranque).
├── data/                  TODO el contenido, en JSON. Ver §4.
├── src/core/   (22 .gd)   lógica pura, sin nodos. Ver §3.
├── src/ui/     (26 .gd)   pantallas y widgets.
├── src/ui/fx/  (8 .gd)    animación, sonido, shaders, tweens.
├── tests/      (25 .gd)   suite propia. `run_tests.gd` es el runner.
├── scripts/               validadores (.mjs), sondas (.gd) y utilidades ffmpeg (.sh)
├── docs/                  este fichero, GDD, MAZOS, MECANICAS, SONIDOS + shots/
└── assets/                448 MB de arte. Ver §5.
```

### src/core — la lógica (sin un solo nodo)

| Fichero | Qué es |
|---|---|
| `combat_engine.gd` | el motor. Fases, `play_card`, ops de carta, intents, `result()` |
| `actions.gd` / `action_queue.gd` / `action.gd` | cola de acciones (R1-R6): nada muta inline |
| `powers.gd` / `power.gd` | estados. Cada uno se suscribe al bus y ENCOLA |
| `card_instance.gd` / `card_template.gd` / `card_group.gd` | cartas y zonas |
| `run_state.gd` | run, economía DEDOS, botín, guardado, espiral |
| `amalgam.gd` / `fusion.gd` / `rung.gd` | fusión |
| `enemy_brain.gd` / `brain_store.gd` | el bestiario que aprende (fichero propio) |
| `seals.gd` | sellos: reescriben la carta, no suman números |
| `rng_service.gd` | streams `combat`, `rewards`, `presentation`, `ai` |
| `save_io.gd` / `db.gd` / `event_bus.gd` / `combatant.gd` | infraestructura |

### src/ui — las pantallas

`game_root.gd` es el shell: cambia de pantalla con barrido y **encola** los
cambios. Combate en `combat_screen.gd`; botín/tienda en `draft_screen.gd` +
`shopkeeper.gd`; cámara en `fusion_screen.gd`; tutorial en `tutorial_screen.gd`;
ESC en `pause_menu.gd`.

---

## 3. Sistemas implementados y dónde viven

### LOS DEDOS (economía) — `run_state.gd`
- `ALQUILER_POR_CARTA = 10` × cartas **prestadas** × ciclo. Sólo pagan alquiler
  las fiadas, no el mazo entero.
- Arrancas con **3 fiadas: una de ataque, una de defensa y una de robo** (una de
  cada, no tres copias). `_clase_basica()` decide cuál es cuál.
- `BOTIN = {combat 80, elite 140, boss 220}`. Sin recibir daño ×2, con racha
  +0.5 por combate limpio hasta ×4.
- `PRECIO_TIER = {1:50, 2:100, 3:150...}`, doblado por vuelta. Sello 70.
- Con **deuda > 0** o **tienda cerrada**, `take_reward` rechaza (la amalgama no:
  se paga con la tienda, no con dedos).
- Comprar **no cierra la tienda**: lo comprado sale del mostrador y sigues.
  Amalgamar sí la cierra.

### EL TUTORIAL — `tutorial_screen.gd`
No es una pantalla: es un **ítem** colgado en medio de una sala de combate sin
bichos y **con la mano vacía** (`CombatEngine.sala_ayuda`). Páginas: ATAQUE →
DEFENSA → ROBO → la mecánica propia del mazo (enseñando cartas que **no** te fía)
→ EL CONTRATO. Al aceptar, las tres cartas caen a la mano y arranca el primer
combate **con esas tres** (`apertura_fiadas`).

Se repite hasta marcar la casilla; se guarda en `user://symbiont_config.json`.

### ¿AYUDA? EN COMBATE — `combat_screen.gd`
Contrato en la esquina inferior izquierda (`AYUDA_RECT`). Si hay un arma nueva
sobre la mesa, **se agita y enciende un `!`**; al pulsarlo explica esa mecánica
(`mecanica_popup.gd`) y queda marcada en `run.mecanicas_vistas`. Si no hay nada
pendiente, abre el tutorial en **modo consulta** (`consulta = true`).

### LOS TRES MAZOS
- **LEPROSO** — veneno + `pagar_vida_max` (baja el techo permanente, NO cuenta
  como daño recibido, no rompe la racha) + pústulas.
- **BURGUÉS** — **cada ataque tira moneda** (cara ×2, cruz +1 deuda), el pago de
  deuda también; y `traspasar_deuda` cuelga toda tu deuda al bicho como hipoteca.
- **MAGO** — cada enemigo nace con un **elemento vulnerable** (stream `ai`); el
  golpe de ese elemento **atraviesa el bloqueo** (`DamageAction.pierce`). Sólo el
  mago lo ve: el panel SE AVECINA le escribe `TEME FUEGO`.

Detalle completo en `docs/MAZOS.md`.

### LA FUSIÓN — `amalgam.gd` + `data/rungs.json`
**Una sola salida**, sin maldiciones. El peldaño (altura + familia del principal)
da el esqueleto; la carta absorbida deja su **firma** (efecto dominante a la
mitad, *fundido* con el que ya hubiera) y su nombre: `Boca Podrida · Dentellada+Miasma`.
De los **2274 pares** de un mazo salen **2219 cartas distintas**.

La cara sale de `_art`/`_art2`/`_art3` en cada peldaño: ids de cartas que **ya
existen en ese mazo**. Nunca la de las dos que entran. No se generó ni una
ilustración.

### EL SONIDO — `src/ui/fx/sfx.gd`
`BANK` mapea clave → lista de candidatos; suena **el primero que existe en disco**,
así que soltar un mp3 nuevo sustituye al prestado sin tocar código. `PITCH` da tono
fijo a los que aún suenan con material prestado. El reproductor **se monta en
`GameRoot._ready` y cuelga de la raíz del árbol**.

---

## 4. data/ — todo el contenido

| Fichero | Qué |
|---|---|
| `cards.json` | 85 cartas. `deck` ausente = leproso |
| `rungs.json` | 132 peldaños de fusión (108 de ascenso), con `_art`/`_art2`/`_art3` |
| `fusion_archetypes.json` | tabla vieja por par de familias, red de seguridad |
| `fusion_rules.json` | 8 recetas concretas (par exacto → carta del catálogo) |
| `enemies.json` / `encounters.json` | bestiario y el acto (combat×3, elite, rest, boss) |

`scripts/validate_data.mjs` valida ops, powers, elementos, textos ≤100 caracteres
y las bandas de balance. **Ejecútalo siempre después de tocar un JSON.**

---

## 5. assets/ — 448 MB

| Carpeta | Qué |
|---|---|
| `cards/art/{leproso,coinflip,mago}/` | 28/31/29 ilustraciones de carta. El nombre del PNG **es** el id de la carta |
| `cards/art/ayuda.png` | el pergamino del tutorial |
| `cards/art/tendero-idle-*.png` | 8 frames del tendero (`framefinal` = las dos peinetas) |
| `hands/` | las manos-cursor por personaje + `_tematicas/` |
| `ui/energia/`, `ui/vida/` | brazos de energía y las 8 bandas del brazo-vida |
| `sfx/{comun,leproso,burgues,mago}/` | 23/8/10/11 sonidos |
| `kenney/` | librería CC0. Sólo se usan 3 clics de interfaz |
| `fonts/`, `seals/`, `game-icons/`, `shaders/`, `ai/` | tipografías, sellos, iconos SVG, shaders, fondos |

---

## 6. ⚠ TRAMPAS DE GODOT QUE YA HAN COSTADO HORAS

Todas fallaban **en silencio**, sin un solo error en consola.

1. **Un Control que para el ratón lo CONSUME.** Si el que para no es el mismo que
   escucha, el clic se pierde. El velo del tutorial se comía los clics y el
   tutorial no pasaba de página. → El nodo **raíz** para y escucha; el velo es
   `MOUSE_FILTER_IGNORE`.
2. **Un botón apagado sigue siendo un botón.** El ítem ¿AYUDA?, oculto tras el
   velo al 22%, seguía tragándose los clics que caían encima. → `IGNORE` al abrir.
3. **Anclas + `size` fijo se SUMAN.** El velo acababa midiendo 5760×3240. → O
   anclas o tamaño, nunca los dos.
4. **Un `CanvasLayer` no recibe la transformada de estiramiento.** En pantalla
   completa el tutorial se dibujaba en un recuadro pequeño. → Control con
   `z_index` alto, nunca una capa aparte.
5. **`Engine.time_scale` es global y las corrutinas se cortan.** El hitstop lo
   pone a 0 y lo restaura tras un `await`; si la pantalla cambia ahí, el reloj se
   queda a cero **para siempre**. → `_exit_tree` lo restaura, y `_do_swap` también.
6. **Un nodo colgado de una pantalla muere con ella.** El reproductor de sonido
   colgaba del combate; la sala del tutorial se lo llevaba y la primera mano iba
   muda. → `Sfx` cuelga de la raíz del árbol.
7. **`uninstall_effect()` no existe en Godot 4.3.** Abortaba la función entera y
   la señal no se emitía nunca. → `custom_effects = []`.
8. **`CharFXTransform.absolute_index` es de Godot 3.** En 4.x es `range.x`. Con el
   nombre viejo, error por glifo y por frame, y el texto en blanco.
9. **Los Tween no corren con el árbol pausado.** El harness dejaba
   `get_tree().paused = true` tras capturar el menú ESC y todo lo posterior salía
   congelado. Parecía que las animaciones estaban rotas.
10. **Emitir `gui_input` a mano NO prueba nada.** Se salta la propagación, que es
    justo donde estaba el fallo. → `viewport.push_input()`, y **mover el ratón
    antes** de pulsar o no hay control bajo el cursor.
11. **`rembg i X X` trunca el fichero.** Entrada y salida distintas, siempre.

---

## 7. Las sondas (`scripts/*_probe.gd`)

| Sonda | Qué garantiza |
|---|---|
| `arranque_probe` | `scenes/main.tscn` monta y llega a la portada |
| `canvas_probe` | el texto de las 177 cartas cabe en su marco |
| `cuelgue_probe` | reloj tras hitstop huérfano · el sonido sobrevive al cambio de pantalla · el ¿AYUDA? pasa páginas **a clics** y se cierra · el cartel de mecánica abre y cierra |
| `swap_race_probe` | pedir el combate mientras la sala entra no cuelga la partida |
| `fusion_matrix_probe` | los 2274 pares dan carta propia, con cara propia |
| `tutorial_flow_probe` | portada → mano → sala → EMPEZAR → combate con 3 cartas |
| `ui_shots` | captura todas las pantallas en `docs/shots/` |

`test_partida_entera.gd` juega **actos completos** de los tres personajes con un
mono determinista. Es lo único que atrapa cuelgues del bucle largo.

---

## 8. Lo que falta

- **9 de los 16 sonidos.** Los que faltan suenan con material del propio juego a
  otro tono (`Sfx.PITCH`) o con Kenney en los tres de interfaz. Cada uno tiene su
  fichero definitivo como PRIMER candidato del banco: sueltas el mp3 y entra solo.
  Pendientes: `comun/energia`, `comun/curar`, `comun/simbiosis`,
  `comun/golpe_fuerte`, `leproso/vida_max`, `mago/grieta`, y los tres de interfaz
  si se quieren propios (`card_hover`, `card_pick`, `ui_click`).
- **Arte propio de fusión.** Hoy cada peldaño reutiliza una carta de su mazo.
- Las 3 variantes temáticas de mano que faltan (beckon, fist, graft).
