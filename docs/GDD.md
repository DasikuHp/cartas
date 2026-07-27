# SYMBIONT — Game Design Document

Deckbuilder roguelike: **Slay the Spire × Spore**. El jugador pilota una criatura que evoluciona
injertándose partes cosechadas de los enemigos que derrota. El mazo ES el cuerpo: cada carta es
un órgano, un reflejo o una secreción de la criatura.

Pilares:
1. **El bestiario es la tienda.** Quieres matar a ese bicho porque quieres su garra.
2. **Rompible con estrategia, no por accidente.** Breaking ≠ destroying: los combos exponenciales
   existen y son el objetivo aspiracional, pero exigen descubrimiento y compromiso (fricción:
   mutar duele ahora, paga después).
3. **La evolución se VE.** Cada injerto cambia el cuerpo de la criatura en pantalla. Ese es
   nuestro "número grande de Balatro".
4. **Información completa.** Los intents de los enemigos son siempre visibles. La suerte se
   planifica, no se sufre.

---

## 1. Loop de juego

**Run** = acto(s) de encuentros encadenados (combate / élite / descanso / jefe — el mapa
ramificado visual llega en fase 2; la lógica consume una secuencia con opciones).

**Combate** (estilo StS): energía por turno (3 base), roba 5, juega cartas contra enemigos con
intents visibles, termina turno, los enemigos ejecutan su intent. Victoria → **harvest + draft**.

**Draft post-combate** (el corazón dopaminérgico): 3 opciones, y el **harvest del enemigo
derrotado es SIEMPRE una de ellas** (su parte, como carta/injerto). Las otras 2 salen del pool
por rareza. Saltarse la recompensa siempre es legal (mazo pequeño = mazo rápido).

**Fase de supervivencia/mixeo** (el "creature creator"): entre combates gestionas el cuerpo —
injertar partes, subir niveles apilando duplicados, (fase 2+) fusionar, pactar simbiosis,
metamorfosear. Aquí se decide si tu build es un ecosistema o un montón de cartas.

## 2. La criatura: partes, rasgos y umbrales — IMPLEMENTADO EN SLICE 1

- Una **parte** (`PartTemplate`) pertenece a una **familia** (fauces, caparazón, glándulas,
  membranas) y aporta stats pasivos por nivel (`per_level`).
- El **nivel de un rasgo** = SUMA de niveles de todas las `PartInstance` del mismo `part_id`
  (5 partes de nivel 1 = rasgo nivel 5 — regla Spore).
- **Umbrales**: a rasgo **≥3** se activa `keyword_level_3` (versión plana, aditiva). A rasgo
  **≥5** la plana se RETIRA y entra `keyword_level_5` (versión exponencial: escala con el nivel
  del rasgo). El multiplicativo vive solo aquí y en las raras — está racionado a propósito.
- Las partes NO son cartas: viven en el cuerpo (pasivas). Las cartas de su familia se benefician
  de sus stats. Cosechar una parte que ya tienes = subir el rasgo (apilar), nunca es basura.

**Economía de escalado (regla global):** lo **aditivo** abunda (stats de partes, +daño, +block);
lo **multiplicativo** se raciona (keywords de nivel 5, raras, y la legendaria). Nunca se reparte
un `×` donde un `+` cuenta la misma historia.

## 3. Harvest — IMPLEMENTADO EN SLICE 1

Cada enemigo declara su `part_drop` (1:1, determinista: el jugador PLANIFICA la cacería). Al
ganar el combate, `CombatEngine.result()` incluye `harvest_part_ids` con las partes de todos los
enemigos derrotados. El draft las ofrece siempre como primera opción.

## 4. Mecánicas especificadas (fases 2-3, NO implementadas en slice 1)

Los spec-tests T23/T24 codifican estos contratos con aritmética pura desde el slice 1.

### 4.1 Fusión (gene splicing) — fase 2
- Fusiona **2 cartas** de **cualquier familia**, incluida una familia consigo misma. Las excepciones (hoy ninguna) viven en `data/fusion_rules.json` → `incompatible`. El tope no es el parentesco: es el plasma, el máx-1-fusión-por-carta y el tenedor.
- La híbrida hereda **ambos** arrays de efectos y coste = `min(costes) + 1`.
- **Cap duro anti-degeneración**: una carta solo puede fusionarse **1 vez** (las híbridas no
  re-fusionan; `fusion_lineage` con 2 entradas bloquea). El recurso de fusión (plasma) es raro.
- Herencia de contadores (usos, progreso de metamorfosis): **MÁXIMO de los padres, nunca suma**
  (evita fusionar-para-duplicar-progreso).
- Suelo verificable: ninguna fusión alcanzable en acto 1 debe resolver combates en 1 turno
  (sims semilladas en fase 2; contrato aritmético en T23 desde hoy).

### 4.2 Simbionte(X) — fase 2
- Cartas con efecto base modesto y un bloque `symbiosis` que se activa por condición sobre OTRA
  carta/familia. **Zona de evaluación declarada POR CARTA** en sus datos, una de:
  `played_this_combat` (X fue jugada este combate) o `in_hand` (X está en tu mano ahora).
  No existe zona "en juego" (no hay permanentes en este diseño; evita un sistema entero).
- Regla anti-feel-bad: la fusión **no puede consumir** una carta referenciada como huésped por
  un Simbionte del mazo (bloqueo en la UI de fusión).

### 4.3 Metamorfosis (digievolución) — fase 3
- Una carta con `metamorphosis: {threshold: N, into: card_id}` se transforma PERMANENTEMENTE
  (a nivel de run) al ser jugada N veces. Espectáculo visual al cruzar el umbral, a mitad de
  combate si toca. Contador `times_played` vive en `CardInstance` (ya existe en slice 1).
- Cruce con fusión: la híbrida hereda el MÁXIMO de `times_played` de sus padres (ver 4.1).

### 4.4 Legendaria duplicadora — "Célula Madre" — fase 3
- Al jugarse, duplica **UNA vez** un contador **aditivo de combate** a elección (block, stacks
  de un power propio) con **cap explícito** (`min(valor, cap)` → valor final ≤ cap×2).
- NUNCA duplica: contadores persistentes entre combates, multiplicadores, niveles de rasgo.
- Exhaust al jugarse. Es la palanca de "romper el juego" visible, escasa y con techo.

## 5. Combate: reglas de resolución de la cola (R1–R6)

Todo efecto es una **acción** encolada en una **cola FIFO central**. Estas reglas van literales
en la cabecera de `action_queue.gd` y tienen un test cada una (T1–T6):

- **R1** — Las acciones se resuelven en orden FIFO estricto de encolado.
- **R2** — Las reacciones (powers que responden a un evento) se encolan al **FINAL**; nada
  interrumpe la acción en curso.
- **R3** — Toda acción re-valida su objetivo al resolverse; objetivo muerto/inexistente → la
  acción **se anula** y emite `action_fizzled`.
- **R4** — Varios powers ante el mismo evento reaccionan en **orden determinista de
  adquisición** (orden de suscripción al bus), nunca orden de árbol de escena.
- **R5** — La cola se **drena por completo** antes de cualquier cambio de fase de la FSM.
- **R6** — Una acción anulada por R3 **no emite eventos de resolución** (no genera reacciones).

FSM de combate: `SETUP → PLAYER_TURN_START → PLAYER_MAIN → PLAYER_TURN_END → ENEMY_TURN →
(PLAYER_TURN_START | VICTORY | DEFEAT)`. Jugar cartas solo es legal en `PLAYER_MAIN`.

**RNG en 3 streams semillados** (combat / rewards / presentation), estado serializable: misma
semilla = misma run (replays, tests, sims de balance). La presentación jamás toca el stream de
lógica.

**Intents**: visibles siempre, con icono + número. `intent_mode: "cycle"` (patrón fijo rotatorio,
mayoría de enemigos) o `"random"` (stream combat, élites).

## 6. Contenido del slice 1

**16 cartas.** Starter (8): 4× Zarpazo (ataque 1⚡ 6 dmg), 3× Caparazón (skill 1⚡ 5 block),
1× Secreción (skill 1⚡ roba 2). Pool comunes (8, 2 por familia): fauces (ataque directo /
multigolpe), caparazón (block / block+espinas), glándulas (veneno / debuff), membranas (robo /
energía). Raras (3): una por eje aditivo-fuerte, defensa-reactiva, motor-de-cartas. Legendaria
(1): "Célula Madre" con `"implemented": false` (spec 4.4 — el loader la acepta, el motor la
rechaza como injugable en slice 1).

**10 partes**: 8 cosechables (1:1 con los 8 enemigos) + 2 de partida (una de fauces, una de
caparazón, nivel 1). **8 enemigos**: 7 normales/élite + jefe "Colmena Alfa" (intents en 2 fases:
enjambre acumulativo → devorar). Bandas de balance (las vigila `scripts/validate_data.mjs`):
daño por energía de comunes 5–7; enemigo normal muere en 3–6 turnos contra el starter; jefe
3–4× HP de un normal.

**Acto 1** (`encounters.json`): combate → combate → élite → descanso → jefe.

## 7. Loop dopaminérgico (contrato de fase 2 — el GDD lo fija, la UI lo cobra)

- **Tween en TODA transición de carta** (robar, hover, arrastrar, jugar, exhaustar), easing
  distinto por transición.
- **Hitstop 60–100 ms + screen shake proporcional al daño** (que el escalado se SIENTA).
- **Number popups escalados por magnitud** (un 500 es físicamente distinto de un 5).
- **Pitch ascendente en cadenas**: cada trigger de una cadena sube un semitono.
- **Cascada de resolución visible**: la cola se anima trigger a trigger; el combo roto solo se
  disfruta si lo ves dispararse 14 veces.
- **La criatura cambia de forma** al injertar cada parte (composición de sprites por slots sobre
  el chasis — assets Kenney Monster Builder + arte IA).
- **Draft con recompensa variable** y fricción deliberada (quitar carta / rechazar recompensa
  como jugada correcta).

## 8. Qué NO hay (decisiones, no huecos)

Sin permanentes en mesa (Simbionte usa mano/historial). Sin maná de colores. Sin reliquias en
slice 1 (fase 2, como "órganos vestigiales"). Sin tienda/oro (el harvest ES la economía). Sin
metaprogresión entre runs por ahora. Mapa ramificado visual: fase 2.
