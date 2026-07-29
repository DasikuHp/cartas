# LOS TRES MAZOS — implementado (29 jul 2026)

Reglas que valen para los tres:

- **Solo se usa el arte que ya existe.** 27 leproso · 29 burgués · 29 mago. Ninguna
  carta nueva sin ilustración; si una mecánica no cabe en el arte disponible, se
  reescribe la mecánica, no se pide arte.
- **FUSIÓN ABSOLUTA: cada pareja, una carta.** El peldaño da el esqueleto (nombre,
  arte, coste, efectos) pero sólo depende de la ALTURA y de la FAMILIA del
  principal, así que por sí solo Chispazo+Muro y Doble Llama+Muro daban la misma
  carta. Ahora lo absorbido deja su FIRMA —su efecto dominante, a la mitad,
  fundido con el que ya hubiera— y su nombre se pega detrás:
  `Boca Podrida · Dentellada+Miasma`. De los 2274 pares que caben dentro de un
  mazo salen **2219 cartas distintas**.
- **Todo fusiona con todo, en todos los peldaños.** `1+1`, `1+2`, `2+3`, `3+3`… Los
  132 peldaños de `data/rungs.json` cubren las 12 familias × las 9 alturas que
  puede dar la escalera. Comprobado con `scripts/fusion_matrix_probe.gd` sobre los
  **2274 pares ordenados** que caben dentro de un mazo: ninguno devuelve a un
  padre, ninguno se queda sin ilustración y ninguno enseña la cara de las cartas
  que entraron.
- **LA CARA TAMBIÉN CAMBIA, y sin generar arte.** Cada peldaño lleva escrito un
  `_art` con el id de una carta que YA existe en ese mazo (24 del leproso, 26 del
  burgués, 26 del mago; las tres básicas quedan fuera del reparto porque son las
  que fusionas). Dentro de cada familia, el arte más gordo se va al peldaño más
  alto. El invariante lo guarda `test_fusion.gd`.
- **Una sola vía de fusión.** Fuera el tenedor de tres brazos y fuera las
  maldiciones: A+B da C. La decisión es qué dos cartas y en qué orden, porque
  `A+B` y `B+A` son entradas distintas de la tabla.
- **Todo nace de 3 básicas.** El mazo inicial son las tres fiadas —ataque, defensa
  y robo, una de cada— y son con las que empiezas el primer combate, literalmente
  las que caen de la animación del contrato.
- Cada mazo tiene UN VERBO propio y escalable, y ese verbo es lo que el tutorial
  explica enseñando cartas que **todavía no te fía**.

---

## 1. EL LEPROSO — *envenena y paga con vida máxima*

**Verbo: PUDRIR.**

### PAGAR CON TECHO — `op: pagar_vida_max`

Sus ocho cartas de peldaño 3 cuestan **una energía menos** y a cambio te quitan
**3 de vida MÁXIMA, permanente**. No es daño recibido: no dispara nada de lo que
reacciona a que te peguen y **no rompe la racha de no-hit**. Puedes cerrar un
combate sin un rasguño, cobrar ×4 en dedos, y aun así haberte gastado nueve
puntos de techo.

Lo que pega nunca baja a coste 0 aunque le toque: el suelo de fusión prohíbe
cartas gratuitas con daño (matarían al jefe en el turno uno) y ese suelo manda.

### LAS PÚSTULAS

Lo que se consume deja una **pústula**: carta de coste 0 que al jugarla tira —
50% inflige 2, 50% se pudre y se va. Pagan alquiler como cualquier otra, así que
llenarse de basura barata es una decisión y no un regalo.

---

## 2. EL BURGUÉS — *traspasa la deuda y tira moneda*

**Verbo: APOSTAR Y ENDEUDAR.**

### LA MONEDA, EN TODAS PARTES

**Cada ataque tira moneda**, sin llevar ninguna carta concreta y sin fusionar
nada: cara y el golpe vale **doble**; cruz y te apuntas **1 de DEUDA**. Al pagar
deuda se tira otra vez: cara y pagas la mitad. Está en el motor
(`CombatEngine._tirar_moneda`) y sólo lo lleva encima el burgués — es lo que hace
que la moneda suene desde el turno 1 en lugar de vivir en ocho cartas.

### LA HIPOTECA — `op: traspasar_deuda`

La Deuda te muerde al cerrar tu turno y **crece sola**. No se quita: se traspasa.
`LA HIPOTECA` (antes EL RESCATE) le cuelga al bicho **todos** tus stacks de golpe,
y a partir de ahí le come a él con las mismas reglas. Cuanta más lleves, más
grande es el traspaso: el riesgo se convierte en munición. Y como la MORA congela
los pagos pero no los traspasos, la hipoteca es además la respuesta a la mora.

---

## 3. EL MAGO — *cada enemigo teme a un elemento*

**Verbo: EXPLOTAR LA GRIETA.**

### EL ELEMENTO VULNERABLE

Cada bicho nace con **un elemento vulnerable al azar** (fuego, escarcha, hierba,
arcano), por el stream `ai` para no tocar el barajado ni el botín. Golpearle con
el suyo **atraviesa el bloqueo**: no se resta, pasa entero, y sigue contando como
ataque (dispara Espinas).

**El mago lo VE y nadie más**: el panel SE AVECINA le escribe `TEME FUEGO` junto
al nombre del bicho. Ésa es su información privilegiada, y sin enseñarla la
mecánica entera sería invisible.

Las 29 cartas del mago llevan su elemento marcado en cada golpe, heredado de su
familia.

---

## 4. Estado

| Pieza | Estado |
|---|---|
| Op `pagar_vida_max` (leproso) | hecho, con tests |
| Pústulas + su tirada 50/50 | hecho |
| Power `hipoteca` + `traspasar_deuda` | hecho, con tests |
| Moneda al pegar y al pagar (burgués) | hecho, con tests |
| Vulnerabilidad elemental + penetración | hecho, con tests |
| El mago ve la grieta en el aviso | hecho |
| Peldaños altos (1+3, 3+1, 2+3, 3+2, 3+3) × 12 familias | hecho (60 nuevos) |
| Tenedor de 3 brazos y maldiciones de fusión | retirados |
| Arte propio por fusión | hecho SIN generar nada: `_art`/`_art2`/`_art3` por peldaño, ids de cartas del mismo mazo; el suplente entra si el titular es una de las dos que entran |
| Fusión absoluta (firma de la absorbida) | hecho, con probe de los 2274 pares |
| Bloqueo al salir del tutorial | arreglado: los cambios de pantalla se encolan (`scripts/swap_race_probe.gd`) |
| Contrato ¿AYUDA? para releer en combate | hecho, esquina inferior izquierda |
| El bicho se agita y explica su arma nueva | hecho (`MecanicaPopup`), una vez por run |
