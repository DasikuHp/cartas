# SPEC — Fase 2 de SYMBIONT (2026-07-26)

Diseño aprobado por el usuario (orden motor-primero). Implementa lo que el README §Fase 2 y el
GDD §4.1–4.2, §7 dejan contratado. Fuera de alcance: reliquias/órganos vestigiales,
metamorfosis (§4.3), Célula Madre (§4.4), metaprogresión, tienda.

## Orden y criterio de done

Bloques secuenciales; cada bloque termina con la suite completa verde
(`godot --headless -s res://tests/run_tests.gd`, exit 0), `node scripts/validate_data.mjs`
verde, y un commit. Los bloques 2–4 añaden playtest real (lanzar el juego, screenshot).

1. **Motor: fusión + Simbionte(X)** (headless, testeado)
2. **Escenas UI jugables** (combate, draft, descanso, fusión)
3. **Juice GDD §7**
4. **Mapa visual ramificado**

## Bloque 1 — Fusión (GDD §4.1)

**`src/core/fusion.gd`** (`RefCounted`, sin nodos, patrón de `powers.gd`):

- `can_fuse(a: CardInstance, b: CardInstance, deck: Array, plasma: int) -> Dictionary`
  → `{ok: bool, reason: String}`. Falla si: plasma < 1; `a == b` (misma instancia);
  familias no compatibles según `data/fusion_rules.json`; cualquiera de las dos ya es
  híbrida (`fusion_lineage` no vacío ⇒ una carta solo se fusiona 1 vez); cualquiera de las
  dos es huésped referenciada por el bloque `symbiosis` de OTRA carta del mazo (regla
  anti-feel-bad de §4.2 — el bloqueo vive en el motor, la UI solo lo muestra).
- `fuse(a, b) -> CardInstance`: híbrida con `fusion_lineage = [a.template_id, b.template_id]`,
  efectos = `a.effects + b.effects` (ambos arrays, en orden a→b), coste = `min(a.cost, b.cost) + 1`,
  contadores (`times_played`, usos) = **MAX de los padres, nunca suma**. Nombre compuesto
  "A-B" (la UI lo trunca si hace falta). Consume 1 plasma (lo descuenta el llamador, `RunState`).
- Serialización: `CardInstance` híbrida guarda lineage + efectos combinados en el save JSON
  y se restaura sin re-derivar (el save es autocontenido, patrón D3).

**`data/fusion_rules.json`**: lista de EXCEPCIONES de familias (por defecto todo par fusiona; no
cartesiano). Contenido inicial: fauces+glándulas, caparazón+membranas, fauces+caparazón.
El validador Node comprueba que toda familia citada existe.

**Plasma**: entero en `RunState` (persistido en save). Fuente: enemigos con
`"drops_plasma": true` en `enemies.json` — la élite y el jefe del acto 1. `RunState` lo
incrementa al procesar la victoria.

**Suelo anti-degeneración (§4.1)**: `tests/test_fusion_floor.gd`. Implementado como cota
peor-caso determinista, ESTRICTAMENTE más fuerte que la sim semillada del plan original
(la mano ideal domina a cualquier mano robada): (1) contrato estructural — el plasma solo
lo pagan élite/jefe, así que la primera híbrida de una run solo puede pelear contra el
jefe; el validador Node además rechaza `drops_plasma` en nodos combat; (2) contrato
aritmético — para CADA híbrida alcanzable, daño máximo turno 1 con mano ideal (híbrida +
mejor relleno por knapsack sin límite de copias + todos los bonus de partes alcanzables +
veneno 1:1) < HP del jefe.

## Bloque 1 — Simbionte(X) (GDD §4.2)

**Datos** (`cards.json`): bloque opcional `symbiosis` en una carta:

```json
{ "host": "<card_id | family:<familia>>",
  "zone": "played_this_combat" | "in_hand",
  "effects": [ ... mismos efectos que effects ... ] }
```

**Motor** (`combat_engine.gd`): al jugar una carta con `symbiosis`, evalúa la condición en
ese momento: `played_this_combat` → el historial de ids jugados este combate (el engine ya
registra o pasa a registrar `played_card_ids`); `in_hand` → la mano actual. Si se cumple,
los `symbiosis.effects` se encolan a continuación de los efectos base (misma acción FIFO,
R1–R6 intactas). Si no, la carta hace solo su efecto base. Sin zona "en juego" (D8).

**Contenido**: 3 cartas simbionte nuevas, una por familia no-fauces (caparazón, glándulas,
membranas), efecto base modesto + symbiosis con host de otra familia (crea la razón de
mantener mazos mixtos). Rareza: común/rara según banda de balance 5–7 dmg/⚡ del validador.

**Validador** (`scripts/validate_data.mjs`): valida esquema `symbiosis` (host existe como
carta o familia, zone ∈ {played_this_combat, in_hand}, effects no vacío) y las bandas de
las cartas nuevas.

**Tests nuevos** (bloque 1): fusión legal/ilegal por cada rama de `can_fuse`; herencia
(efectos, coste, MAX de contadores); bloqueo de huésped; símbionte activo/inactivo por cada
zona; plasma (drop y consumo); round-trip de save con híbrida; sim del suelo. T23/T24
existentes deben seguir pasando sin tocar.

## Bloque 2 — Escenas UI

Regla general: la UI **lee eventos del `event_bus` y llama a la API pública del motor**
(`CombatEngine`, `RunState`); jamás toca los streams de RNG de lógica (D5). Texto SIEMPRE
renderizado por la UI: título Cinzel, cuerpo Alegreya (ya en `assets/fonts/`). Paleta y
outline según `docs/ART_DIRECTION.md`; tema central `scenes/theme/symbiont_theme.tres`.

Escenas (`scenes/`) con scripts en `src/ui/`:

- **`main.tscn`** — shell: arranca/carga run (`RunState` + `save_io`), cambia entre
  combate/draft/descanso/mapa según el estado del run.
- **`combat.tscn`** — criatura compuesta por slots (chasis + partes, offsets por slot según
  ART_DIRECTION; anclajes verificados con screenshot en esta fase), enemigos con intent
  visible (icono + número siempre), mano de cartas (Control por carta: marco Kenney, icono
  game-icons tintado por familia, texto UI), energía, botón fin de turno, HP/block/powers.
- **`draft.tscn`** — 3 opciones post-combate, harvest del derrotado SIEMPRE primera opción,
  saltar recompensa siempre legal.
- **`rest.tscn`** — curar o quitar carta (lo que `RunState` ya soporte; no añadir opciones nuevas).
- **`fusion.tscn`** — pantalla de fusión en descanso/entre combates: seleccionar 2 cartas,
  muestra `can_fuse.reason` cuando bloquea (incluido huésped de simbionte), vista previa de
  la híbrida, gasta plasma.

Done del bloque: run del acto 1 completable con ratón de principio a fin (combate → draft →
élite → descanso → jefe), screenshots de cada escena tomados lanzando el juego real.

## Bloque 3 — Juice (GDD §7, contrato)

Todo en `src/ui/fx/`, alimentado por eventos del bus (la lógica no espera a la presentación):

- Tween en TODA transición de carta (robar/hover/arrastrar/jugar/exhaustar), easing distinto
  por transición.
- Hitstop 60–100 ms + screen shake proporcional al daño.
- Number popups escalados por magnitud (un 500 físicamente distinto de un 5).
- Pitch ascendente: +1 semitono por trigger encadenado en la misma cascada.
- Cascada de resolución visible: la cola FIFO se anima trigger a trigger.
- La criatura se re-compone visualmente al injertar cada parte (draft → cuerpo).

Audio: sin assets de audio nuevos de pago; ffmpeg/synth local o silencio con pitch-hook
listo si no hay SFX decentes CC0 ya en assets (no comprar nada; anotar pendiente en
`assets/PENDING.md` si falta).

## Bloque 4 — Mapa visual ramificado

- **`src/core/map_gen.gd`** (RefCounted, headless-testeable): genera acto como capas de 2–3
  nodos (tipos: combate/élite/descanso/jefe final único), aristas hacia la capa siguiente
  (cada nodo ≥1 salida, sin cruces imposibles), semillado con el stream `rewards` (D5: no se
  añade cuarto stream). La secuencia actual de `encounters.json` pasa a ser la banda de
  composición (cuántos de cada tipo), no una lista fija.
- **`RunState`**: posición actual + nodos visitados en el save; elegir salida = avanzar.
  Compatibilidad: si el save viejo no tiene mapa, se genera con la semilla del run.
- **`map.tscn`**: pinta el grafo (nodos con icono por tipo, camino recorrido resaltado),
  clic solo en salidas legales.
- Tests headless: determinismo (misma semilla = mismo mapa), conectividad (todo nodo alcanza
  al jefe), bandas de composición respetadas, round-trip de save.

## Riesgos aceptados

- Anclajes de sprites de criatura: se verifican con el juego lanzado en esta fase (era la
  primera tarea pendiente del README); si un offset queda feo se ajusta a ojo con screenshot.
- El sim del suelo de fusión usa política greedy simple — cubre el contrato "ninguna fusión
  alcanzable gana en 1 turno", no pretende ser un solver óptimo.
