# PLAN — mazo 2 · COIN-FLIP (EL BURGUÉS)

Plan de cartas ANTES de tocar código, como se pidió. Diseñado desde **las manos que
ya están en disco** y con el molde del leproso (27 plantillas, escalera, espejo
negativo). Los prompts de TODAS las cartas están al final, listos para copiar y
pegar con la referencia que elijas.

---

## 1. Las manos mandan

Las ocho manos del burgués ya recortadas, y qué le toca a cada una en el mazo:

| Mano | Gesto | Uso en el mazo |
|---|---|---|
| `point` | índice arriba | reposo (ya cableada) |
| `pinch` | pellizco | agarrar carta (ya cableada) |
| `flip` | peineta | final de TODA carta de daño (ya) |
| `ok` | el OK | final de TODA defensa · "trato hecho" (ya) |
| `coin` | moneda girando | **toda carta con TIRADA, al jugarla** |
| `catch` | puño con luz dorada | **la espera del resultado** — el frame que más paga |
| `rub` | frotar los dedos | cartas de DEUDA: pagar, refinanciar, usura |
| `palm` | palma pidiendo | cartas de cobro: robo, energía, influencia |

La secuencia de una apuesta es `coin → catch → ok/flip` (la cadena de dos ya existe
en `set_pose`; encadenar tres es cableado de la fase de código). **Toda tirada
enseña el lanzamiento**: nada de amañar el RNG, la honestidad es enseñar la moneda.

Consecuencia de diseño: el mazo necesita MUCHAS cartas con tirada (para que `coin`
y `catch` vivan), un puñado de cartas de deuda (para `rub`) y motor de robo/energía
(para `palm`). El reparto de abajo sale de ahí.

## 2. La mecánica: LA TIRADA y el DOBLE O NADA

**Tirada** (nueva op de motor, fase de código): `{"op":"flip","win":[…],"lose":[…]}`.
50/50 del stream `combat` — determinista por semilla, como todo.

**DOBLE O NADA** (el núcleo): las cartas marcadas `doble` abren, al GANAR, la
decisión de relanzar con el ForkPanel que ya existe (dos brazos: COBRAR / RELANZAR).
Cada relance dobla el bote y sube lo que pierdes si cae cruz: la DEUDA acumulada
del bote entero. Perder nunca es "no pasa nada" — una racha mala es un evento.

**Regla de balance de toda tirada** (así se leen las cartas de abajo):
- GANAR ≈ el doble de una carta plana del mismo coste.
- PERDER ≈ la mitad de una carta plana, o nada, MÁS deuda.
- Esperanza ligeramente por encima de la carta plana: cobras por asumir varianza,
  pero la varianza es real.

## 3. La escalera del oro: DEUDA → MORA → EMBARGO

Espejo EXACTO de la escalera de la carne, pero sobre EL JUGADOR — el leproso pudre
al rival, el burgués se hipoteca a sí mismo:

| Estado | Asociación | Mecánica (espejo) |
|---|---|---|
| **DEUDA** | el interés compuesto | te muerde al acabar tu turno y **CRECE 1** (la Pudredumbre mengua; la deuda nunca) |
| **MORA** | el moroso no elige | la DEUDA **deja de poder pagarse** (espejo de Gangrena: cambia la regla, no suma) |
| **EMBARGO** | te quitan lo tuyo | al acabar el combate **pierdes 1 carta del MAZO por stack** (espejo de Lepra: salta del combate a la run) |

- Se PAGA con cartas (`pay_debt`): PATRIMONIO e INTERÉS traen pagos. Pagar pronto o
  bola de nieve — a 5+ de deuda el combate se pone feo solo.
- MORA solo entra por legendarias y por relanzar de más. EMBARGO solo entra
  **autoinfligido** (tu propia avaricia), y cierra por fin el agujero que tú mismo
  señalaste: *"nada te quita cartas"*.
- Powers nuevos de motor: `deuda`, `mora`, `embargo` (fase de código, espejo de
  pudredumbre/gangrena/lepra en `powers.gd`).

## 4. Las cuatro familias y su color

Mismas cuatro ranuras del molde, color de maestra por familia (como el leproso:
carmesí/ocre/ácido/turquesa):

| Familia | Ranura | Color de acento | Mano |
|---|---|---|---|
| **CONTRATO** | daño | rojo lacre (sealing wax) | → peineta |
| **PATRIMONIO** | bloqueo | oro viejo / ámbar | → OK |
| **INTERÉS** | estado (deuda y tiradas) | verde bilis de billete | `coin`/`rub` |
| **INFLUENCIA** | motor (robo/energía) | azul acero con humo | `palm` |

## 5. El mazo: 27 plantillas (espejo del leproso)

Mismo esqueleto: 3 starter · 12 comunes (3 con simbiosis) · 3 raras · 9 legendarias
"Consumir". STARTER de 10 con las cuatro familias desde el turno 1.

### STARTER (10 cartas, 5 plantillas)

| # | Carta | Familia | Coste | Texto |
|---|---|---|---|---|
| 4× | **Letra de Cambio** | contrato | 1 | Inflige 6 de daño. |
| 3× | **Aval** | patrimonio | 1 | Gana 5 de bloqueo. |
| 1× | **Doble Cobro** | contrato | 1 | Inflige 3 de daño dos veces. |
| 1× | **Soborno** | influencia | 1 | Roba 2 cartas. |
| 1× | **Cara o Cruz** | interes | 1 | TIRADA — cara: inflige 10 de daño. Cruz: ganas 2 de DEUDA. (subido de 8 a 10 para entrar en la banda 5-7 de daño esperado por energía) |

La moneda está en la mano inicial igual que el Miasma metía la cuarta familia: el
primer combate ya enseña `coin → catch` y la primera deuda.

### Comunes (12)

| Carta | Familia | Coste | Texto |
|---|---|---|---|
| **Cobro Ejecutivo** | contrato | 2 | Inflige 12 de daño. |
| **Cláusula Abusiva** | contrato | 1 | TIRADA — cara: 9 de daño. Cruz: 4 de daño y 1 DEUDA. |
| **Caja Fuerte** | patrimonio | 2 | Gana 11 de bloqueo. |
| **Póliza** | patrimonio | 1 | Gana 4 de bloqueo y paga 1 DEUDA. |
| **Interés Compuesto** | interes | 1 | TIRADA — cara: roba 2 y paga 1 DEUDA. Cruz: 2 DEUDA. |
| **Refinanciación** | interes | 1 | Paga 3 DEUDA. Consumir. |
| **Propina** | influencia | 0 | Roba 1 carta. |
| **Untar la Mano** | influencia | 1 | Gana 1 de energía y roba 1 carta. |
| **A Sueldo** | influencia | 1 | TIRADA — cara: 2 de energía. Cruz: 1 DEUDA. |
| **Aval Solidario** | patrimonio | 1 | Gana 4 de bloqueo. Simbiosis — si jugaste CONTRATO este combate: +2 de bloqueo y paga 1 DEUDA. |
| **Comisión** | contrato | 1 | Inflige 5 de daño. Simbiosis — si tienes Soborno en la mano: roba 1. (4→5 por la banda de daño/energía) |
| **Testaferro** | influencia | 1 | Gana 3 de bloqueo. Simbiosis — si tienes una carta de INTERÉS en la mano: roba 1. |

### Raras (3)

| Carta | Familia | Coste | Texto |
|---|---|---|---|
| **Triple Cobro** | contrato | 2 | Inflige 5 de daño tres veces. |
| **Fondo Blindado** | patrimonio | 2 | Gana 8 de bloqueo y paga 2 DEUDA. |
| **Nómina** | influencia | 1 | Roba 2 cartas y gana 1 de energía. |

### Legendarias (9, todas Consumir)

| Carta | Familia | Coste | Texto |
|---|---|---|---|
| **EL MONOPOLIO** | contrato | 2 | Inflige 14 de daño y gana 10 de bloqueo. |
| **LA SUBASTA** | interes | 2 | TIRADA, DOBLE O NADA — bote inicial: 10 de daño. Cada relance dobla el bote; si cae cruz, pierdes el bote y ganas 2 DEUDA por relance. |
| **EL PATRÓN ORO** | patrimonio | 2 | Gana 20 de bloqueo y paga 3 DEUDA. |
| **LA USURA** | interes | 1 | TIRADA — cara: 9 de daño y paga 2 DEUDA. Cruz: 3 DEUDA y 1 MORA. |
| **LA MANO QUE MECE** | influencia | 2 | Gana 16 de bloqueo y 3 de Fuerza. |
| **EL DIVIDENDO** | interes | 1 | TIRADA — cara: roba 3 y 2 de energía. Cruz: 2 DEUDA. |
| **EL RESCATE** | patrimonio | 2 | Gana 14 de bloqueo y paga TODA la DEUDA (la MORA se queda). |
| **A DOBLE O NADA** | interes | 1 | TIRADA, DOBLE O NADA — bote: 6 de daño. Relanzable hasta 3 veces. |
| **EL EMBARGO** | contrato | 2 | Inflige 18 de daño. Ganas 1 EMBARGO: al acabar el combate pierdes 1 carta del mazo. |

EL EMBARGO es la carta-tesis del mazo: el poder más barato del juego con el precio
más caro, y te lo cobras tú.

### Balance positivas / negativas — los números que lo sostienen

- **7 de 27 plantillas tiran moneda** (las manos `coin`/`catch` se ven en toda
  partida); 5 pagan deuda; 2 tocan MORA/EMBARGO.
- **Presupuesto de deuda**: el starter genera ~1 DEUDA esperada por combate (solo
  Cara o Cruz), pagable con la primera Póliza. Un mazo goloso de tiradas genera
  4–6, y necesita PATRIMONIO o revienta: esa es la decisión de draft.
- La DEUDA muerde `stacks` al fin de tu turno Y crece +1: dejarla 3 turnos ya
  duele más que cualquier cruz individual. El castigo es la procrastinación, no
  la mala suerte.
- **Espejo numérico exacto con el leproso** donde no hay tirada (6/5/12/11/3×2…):
  las dos clases básicas son intercambiables en poder; lo que cambia es la
  varianza y la presión de mazo.

## 6. Qué NO está en este plan (a propósito)

- **Peldaños de fusión del burgués** (`rungs` propios): se diseñan cuando el mazo
  base esté jugado — el molde dice ~5 cartas por peldaño y dirección asimétrica.
- **La MONEDA VFX**: ya tienes tus tres PNG en `assets/cards/art/coinflip/vfx/`.
- **Iconos de DEUDA/MORA/EMBARGO** en el strip: arrancan con SVG de game-icons
  (montón de monedas / reloj de arena / mazo de juez) y el lacre llega después.
- **Todo el código**: ops `flip`/`pay_debt`, powers, ForkPanel del doble o nada,
  EFFECT_POSE del burgués, deck por personaje. Va en la fase siguiente, con plan
  propio y tests (T-contratos como la escalera).

---

## 7. LOS PROMPTS — 27, copiar y pegar

Reglas de uso (las mismas que funcionaron con el leproso y las manos):
- **Tu referencia manda**: cada prompt empieza diciendo que siga el tema y la
  coherencia del burgués de la referencia adjunta. No describo la referencia.
- `nano_banana` · **3:4** · una imagen por prompt. Tras generar: rembg + recorte
  (el pipeline de siempre; NUNCA recortar por lote una carpeta ya ajustada).
- Los sujetos son OBJETOS EN SECO para no despertar la moderación: nada de carne
  abierta ni sangre — lacre, papel, oro y humo.
- Para emparejar generaciones con huecos después: **por texto del prompt**, nunca
  por fecha.

Base compartida (va YA incluida en cada prompt de abajo):

> Follow the exact theme, style and coherence of el burgués from the attached
> reference. Dark macabre gothic illustration for a horror card game. Ink wash
> with etching crosshatch texture, hand-drawn, painterly not photographic.
> Desaturated bone-white and ash-grey palette with sickly amber highlights and
> deep cold shadows. Tim Burton silhouette: spindly, elongated, unsettling. Pure
> flat black background edge to edge. NO paper border, NO frame, no text, no
> watermark.

### STARTER

**card_letra_cambio · Letra de Cambio (contrato)**
> Follow the exact theme, style and coherence of el burgués from the attached reference. Dark macabre gothic illustration for a horror card game: a single folded promissory note held out by a gloved hand with a white starched cuff and gold cufflink, the paper stamped with a dripping sealing-wax seal, accents of sealing-wax red. Ink wash with etching crosshatch texture, hand-drawn, painterly not photographic. Desaturated bone-white and ash-grey palette with sickly amber highlights and deep cold shadows. Tim Burton silhouette: spindly, elongated, unsettling. Pure flat black background edge to edge. NO paper border, NO frame, no text, no watermark.

**card_aval · Aval (patrimonio)**
> Follow the exact theme, style and coherence of el burgués from the attached reference. Dark macabre gothic illustration for a horror card game: a small iron strongbox with brass corners and a heavy padlock, a wax-sealed document tucked under its lid, accents of old gold. Ink wash with etching crosshatch texture, hand-drawn, painterly not photographic. Desaturated bone-white and ash-grey palette with sickly amber highlights and deep cold shadows. Tim Burton silhouette: spindly, elongated, unsettling. Pure flat black background edge to edge. NO paper border, NO frame, no text, no watermark.

**card_doble_cobro · Doble Cobro (contrato)**
> Follow the exact theme, style and coherence of el burgués from the attached reference. Dark macabre gothic illustration for a horror card game: two identical promissory notes fanned like playing cards, each with its own red wax seal, one slightly torn, accents of sealing-wax red. Ink wash with etching crosshatch texture, hand-drawn, painterly not photographic. Desaturated bone-white and ash-grey palette with sickly amber highlights and deep cold shadows. Tim Burton silhouette: spindly, elongated, unsettling. Pure flat black background edge to edge. NO paper border, NO frame, no text, no watermark.

**card_soborno · Soborno (influencia)**
> Follow the exact theme, style and coherence of el burgués from the attached reference. Dark macabre gothic illustration for a horror card game: a leather pouch discreetly passed between two gloved hands with starched cuffs, gold coins slipping out, wisps of cigar smoke, accents of steel blue smoke. Ink wash with etching crosshatch texture, hand-drawn, painterly not photographic. Desaturated bone-white and ash-grey palette with sickly amber highlights and deep cold shadows. Tim Burton silhouette: spindly, elongated, unsettling. Pure flat black background edge to edge. NO paper border, NO frame, no text, no watermark.

**card_cara_o_cruz · Cara o Cruz (interes)**
> Follow the exact theme, style and coherence of el burgués from the attached reference. Dark macabre gothic illustration for a horror card game: a thick gold coin spinning on a marble tabletop, motion blur ring around it, its shadow split in two directions, accents of banknote bile green. Ink wash with etching crosshatch texture, hand-drawn, painterly not photographic. Desaturated bone-white and ash-grey palette with sickly amber highlights and deep cold shadows. Tim Burton silhouette: spindly, elongated, unsettling. Pure flat black background edge to edge. NO paper border, NO frame, no text, no watermark.

### COMUNES

**card_cobro_ejecutivo · Cobro Ejecutivo (contrato)**
> Follow the exact theme, style and coherence of el burgués from the attached reference. Dark macabre gothic illustration for a horror card game: a massive ledger slammed shut with a gavel resting on top, papers crushed under its weight, a red wax seal cracked in half, accents of sealing-wax red. Ink wash with etching crosshatch texture, hand-drawn, painterly not photographic. Desaturated bone-white and ash-grey palette with sickly amber highlights and deep cold shadows. Tim Burton silhouette: spindly, elongated, unsettling. Pure flat black background edge to edge. NO paper border, NO frame, no text, no watermark.

**card_clausula_abusiva · Cláusula Abusiva (contrato)**
> Follow the exact theme, style and coherence of el burgués from the attached reference. Dark macabre gothic illustration for a horror card game: a contract scroll unrolling far too long, the fine print at the bottom curling like hooks, a quill pen stabbed through the paper, accents of sealing-wax red. Ink wash with etching crosshatch texture, hand-drawn, painterly not photographic. Desaturated bone-white and ash-grey palette with sickly amber highlights and deep cold shadows. Tim Burton silhouette: spindly, elongated, unsettling. Pure flat black background edge to edge. NO paper border, NO frame, no text, no watermark.

**card_caja_fuerte · Caja Fuerte (patrimonio)**
> Follow the exact theme, style and coherence of el burgués from the attached reference. Dark macabre gothic illustration for a horror card game: a tall bank vault door ajar, combination dial like a clock face, gold bars stacked in the darkness inside, accents of old gold. Ink wash with etching crosshatch texture, hand-drawn, painterly not photographic. Desaturated bone-white and ash-grey palette with sickly amber highlights and deep cold shadows. Tim Burton silhouette: spindly, elongated, unsettling. Pure flat black background edge to edge. NO paper border, NO frame, no text, no watermark.

**card_poliza · Póliza (patrimonio)**
> Follow the exact theme, style and coherence of el burgués from the attached reference. Dark macabre gothic illustration for a horror card game: an insurance policy document under a brass paperweight shaped like a small umbrella, a neat stack of coins beside it, accents of old gold. Ink wash with etching crosshatch texture, hand-drawn, painterly not photographic. Desaturated bone-white and ash-grey palette with sickly amber highlights and deep cold shadows. Tim Burton silhouette: spindly, elongated, unsettling. Pure flat black background edge to edge. NO paper border, NO frame, no text, no watermark.

**card_interes_compuesto · Interés Compuesto (interes)**
> Follow the exact theme, style and coherence of el burgués from the attached reference. Dark macabre gothic illustration for a horror card game: a spiral of gold coins growing outward from a single coin, each loop of the spiral larger and darker, accents of banknote bile green. Ink wash with etching crosshatch texture, hand-drawn, painterly not photographic. Desaturated bone-white and ash-grey palette with sickly amber highlights and deep cold shadows. Tim Burton silhouette: spindly, elongated, unsettling. Pure flat black background edge to edge. NO paper border, NO frame, no text, no watermark.

**card_refinanciacion · Refinanciación (interes)**
> Follow the exact theme, style and coherence of el burgués from the attached reference. Dark macabre gothic illustration for a horror card game: a debt ledger page being torn in half over a candle flame from off-frame, the halves curling as they burn at the edges, accents of banknote bile green. Ink wash with etching crosshatch texture, hand-drawn, painterly not photographic. Desaturated bone-white and ash-grey palette with sickly amber highlights and deep cold shadows. Tim Burton silhouette: spindly, elongated, unsettling. Pure flat black background edge to edge. NO paper border, NO frame, no text, no watermark. NO candle, no flame inside the frame.

**card_propina · Propina (influencia)**
> Follow the exact theme, style and coherence of el burgués from the attached reference. Dark macabre gothic illustration for a horror card game: a single gold coin left on a silver tray, a folded white glove beside it, accents of steel blue smoke. Ink wash with etching crosshatch texture, hand-drawn, painterly not photographic. Desaturated bone-white and ash-grey palette with sickly amber highlights and deep cold shadows. Tim Burton silhouette: spindly, elongated, unsettling. Pure flat black background edge to edge. NO paper border, NO frame, no text, no watermark.

**card_untar_la_mano · Untar la Mano (influencia)**
> Follow the exact theme, style and coherence of el burgués from the attached reference. Dark macabre gothic illustration for a horror card game: an open palm in a white glove with coins melting into golden liquid dripping between the fingers, accents of steel blue smoke. Ink wash with etching crosshatch texture, hand-drawn, painterly not photographic. Desaturated bone-white and ash-grey palette with sickly amber highlights and deep cold shadows. Tim Burton silhouette: spindly, elongated, unsettling. Pure flat black background edge to edge. NO paper border, NO frame, no text, no watermark.

**card_a_sueldo · A Sueldo (influencia)**
> Follow the exact theme, style and coherence of el burgués from the attached reference. Dark macabre gothic illustration for a horror card game: a marionette cross-bar held by a gloved hand, the strings ending in small gold coins instead of a puppet, accents of steel blue smoke. Ink wash with etching crosshatch texture, hand-drawn, painterly not photographic. Desaturated bone-white and ash-grey palette with sickly amber highlights and deep cold shadows. Tim Burton silhouette: spindly, elongated, unsettling. Pure flat black background edge to edge. NO paper border, NO frame, no text, no watermark.

**card_aval_solidario · Aval Solidario (patrimonio)**
> Follow the exact theme, style and coherence of el burgués from the attached reference. Dark macabre gothic illustration for a horror card game: two wax seals joined by a ribbon on the same document, one seal noticeably larger than the other, accents of old gold. Ink wash with etching crosshatch texture, hand-drawn, painterly not photographic. Desaturated bone-white and ash-grey palette with sickly amber highlights and deep cold shadows. Tim Burton silhouette: spindly, elongated, unsettling. Pure flat black background edge to edge. NO paper border, NO frame, no text, no watermark.

**card_comision · Comisión (contrato)**
> Follow the exact theme, style and coherence of el burgués from the attached reference. Dark macabre gothic illustration for a horror card game: a pair of brass scales with a stack of coins on one plate and a smaller skimmed pile beside it on the table, accents of sealing-wax red. Ink wash with etching crosshatch texture, hand-drawn, painterly not photographic. Desaturated bone-white and ash-grey palette with sickly amber highlights and deep cold shadows. Tim Burton silhouette: spindly, elongated, unsettling. Pure flat black background edge to edge. NO paper border, NO frame, no text, no watermark.

**card_testaferro · Testaferro (influencia)**
> Follow the exact theme, style and coherence of el burgués from the attached reference. Dark macabre gothic illustration for a horror card game: an empty tailcoat suit standing upright as if worn, a blank oval mirror where the head should be, a signature quill in its sleeve, accents of steel blue smoke. Ink wash with etching crosshatch texture, hand-drawn, painterly not photographic. Desaturated bone-white and ash-grey palette with sickly amber highlights and deep cold shadows. Tim Burton silhouette: spindly, elongated, unsettling. Pure flat black background edge to edge. NO paper border, NO frame, no text, no watermark.

### RARAS

**card_triple_cobro · Triple Cobro (contrato)**
> Follow the exact theme, style and coherence of el burgués from the attached reference. Dark macabre gothic illustration for a horror card game: three promissory notes nailed to a wooden post one above another, each with a red wax seal, the nails bent from force, accents of sealing-wax red. Ink wash with etching crosshatch texture, hand-drawn, painterly not photographic. Desaturated bone-white and ash-grey palette with sickly amber highlights and deep cold shadows. Tim Burton silhouette: spindly, elongated, unsettling. Pure flat black background edge to edge. NO paper border, NO frame, no text, no watermark.

**card_fondo_blindado · Fondo Blindado (patrimonio)**
> Follow the exact theme, style and coherence of el burgués from the attached reference. Dark macabre gothic illustration for a horror card game: a squat armored chest wrapped in riveted iron bands, gold coins fused into the seams as if the metal grew around them, accents of old gold. Ink wash with etching crosshatch texture, hand-drawn, painterly not photographic. Desaturated bone-white and ash-grey palette with sickly amber highlights and deep cold shadows. Tim Burton silhouette: spindly, elongated, unsettling. Pure flat black background edge to edge. NO paper border, NO frame, no text, no watermark.

**card_nomina · Nómina (influencia)**
> Follow the exact theme, style and coherence of el burgués from the attached reference. Dark macabre gothic illustration for a horror card game: a row of small wage envelopes hanging from a string by clothespins, each envelope stamped with a coin-shaped seal, accents of steel blue smoke. Ink wash with etching crosshatch texture, hand-drawn, painterly not photographic. Desaturated bone-white and ash-grey palette with sickly amber highlights and deep cold shadows. Tim Burton silhouette: spindly, elongated, unsettling. Pure flat black background edge to edge. NO paper border, NO frame, no text, no watermark.

### LEGENDARIAS

**card_monopolio · EL MONOPOLIO (contrato)**
> Follow the exact theme, style and coherence of el burgués from the attached reference. Dark macabre gothic illustration for a horror card game: a towering top hat casting a shadow that swallows a row of tiny crooked houses beneath it, a cigar resting on the brim, accents of sealing-wax red. Ink wash with etching crosshatch texture, hand-drawn, painterly not photographic. Desaturated bone-white and ash-grey palette with sickly amber highlights and deep cold shadows. Tim Burton silhouette: spindly, elongated, unsettling. Pure flat black background edge to edge. NO paper border, NO frame, no text, no watermark.

**card_subasta · LA SUBASTA (interes)**
> Follow the exact theme, style and coherence of el burgués from the attached reference. Dark macabre gothic illustration for a horror card game: an auction gavel mid-strike over a pedestal piled with gold coins, several spinning coins suspended in the air around it, accents of banknote bile green. Ink wash with etching crosshatch texture, hand-drawn, painterly not photographic. Desaturated bone-white and ash-grey palette with sickly amber highlights and deep cold shadows. Tim Burton silhouette: spindly, elongated, unsettling. Pure flat black background edge to edge. NO paper border, NO frame, no text, no watermark.

**card_patron_oro · EL PATRÓN ORO (patrimonio)**
> Follow the exact theme, style and coherence of el burgués from the attached reference. Dark macabre gothic illustration for a horror card game: a single colossal gold ingot standing upright like a monolith, tiny stamped lettering ring on its face, coins bowing around its base like pilgrims, accents of old gold. Ink wash with etching crosshatch texture, hand-drawn, painterly not photographic. Desaturated bone-white and ash-grey palette with sickly amber highlights and deep cold shadows. Tim Burton silhouette: spindly, elongated, unsettling. Pure flat black background edge to edge. NO paper border, NO frame, no text, no watermark.

**card_usura · LA USURA (interes)**
> Follow the exact theme, style and coherence of el burgués from the attached reference. Dark macabre gothic illustration for a horror card game: a coin purse squeezed by a winding screw press, coins bulging through the leather seams, a drop of molten gold falling, accents of banknote bile green. Ink wash with etching crosshatch texture, hand-drawn, painterly not photographic. Desaturated bone-white and ash-grey palette with sickly amber highlights and deep cold shadows. Tim Burton silhouette: spindly, elongated, unsettling. Pure flat black background edge to edge. NO paper border, NO frame, no text, no watermark.

**card_mano_que_mece · LA MANO QUE MECE (influencia)**
> Follow the exact theme, style and coherence of el burgués from the attached reference. Dark macabre gothic illustration for a horror card game: a gloved hand with starched cuff and gold cufflink resting on a city skyline as if it were a chessboard, chimneys leaning under the fingers, cigar smoke curling above, accents of steel blue smoke. Ink wash with etching crosshatch texture, hand-drawn, painterly not photographic. Desaturated bone-white and ash-grey palette with sickly amber highlights and deep cold shadows. Tim Burton silhouette: spindly, elongated, unsettling. Pure flat black background edge to edge. NO paper border, NO frame, no text, no watermark.

**card_dividendo · EL DIVIDENDO (interes)**
> Follow the exact theme, style and coherence of el burgués from the attached reference. Dark macabre gothic illustration for a horror card game: a cornucopia made of rolled banknotes spilling gold coins onto a marble table, a champagne coupe overflowing with smaller coins, accents of banknote bile green. Ink wash with etching crosshatch texture, hand-drawn, painterly not photographic. Desaturated bone-white and ash-grey palette with sickly amber highlights and deep cold shadows. Tim Burton silhouette: spindly, elongated, unsettling. Pure flat black background edge to edge. NO paper border, NO frame, no text, no watermark.

**card_rescate · EL RESCATE (patrimonio)**
> Follow the exact theme, style and coherence of el burgués from the attached reference. Dark macabre gothic illustration for a horror card game: a huge iron key laid across a shredded pile of debt papers, a broken shackle beneath them, one wax seal split cleanly in two, accents of old gold. Ink wash with etching crosshatch texture, hand-drawn, painterly not photographic. Desaturated bone-white and ash-grey palette with sickly amber highlights and deep cold shadows. Tim Burton silhouette: spindly, elongated, unsettling. Pure flat black background edge to edge. NO paper border, NO frame, no text, no watermark.

**card_a_doble_o_nada · A DOBLE O NADA (interes)**
> Follow the exact theme, style and coherence of el burgués from the attached reference. Dark macabre gothic illustration for a horror card game: three gold coins frozen mid-air in a rising arc, each larger than the last, the largest at the top beginning to crack, accents of banknote bile green. Ink wash with etching crosshatch texture, hand-drawn, painterly not photographic. Desaturated bone-white and ash-grey palette with sickly amber highlights and deep cold shadows. Tim Burton silhouette: spindly, elongated, unsettling. Pure flat black background edge to edge. NO paper border, NO frame, no text, no watermark.

**card_embargo · EL EMBARGO (contrato)**
> Follow the exact theme, style and coherence of el burgués from the attached reference. Dark macabre gothic illustration for a horror card game: a house-shaped birdcage with a red wax seal for a lock, furniture silhouettes packed inside, a court gavel hanging above it like a pendulum, accents of sealing-wax red. Ink wash with etching crosshatch texture, hand-drawn, painterly not photographic. Desaturated bone-white and ash-grey palette with sickly amber highlights and deep cold shadows. Tim Burton silhouette: spindly, elongated, unsettling. Pure flat black background edge to edge. NO paper border, NO frame, no text, no watermark.
