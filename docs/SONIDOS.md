# SONIDOS QUE FALTAN — lista de encargo

Formato: **mp3, mono, 44.1 kHz**. Cortos salvo donde diga otra cosa. El nombre del
fichero es el de la tabla, exacto y en minúsculas.

**Dónde dejarlos** (crea las carpetas si no existen):

```
assets/sfx/comun/       los que suenan en los tres mazos
assets/sfx/leproso/
assets/sfx/burgues/
assets/sfx/mago/
```

Los siete mp3 del mago que ya hiciste los muevo yo de
`assets/cards/art/mago/vfx/soundeffets/` a `assets/sfx/mago/`. No los toques.

Cuando sueltes un fichero con su nombre exacto, entra solo: el código lo busca por
nombre y si no está usa el sintetizado de ahora. No hay que tocar nada.

---

## LO QUE FALTA (29 jul, tras colocar los 35)

Colocados 42 sonidos (35 nuevos + los 7 del mago que ya estaban). Los `.wav`
sintetizados se **borraron**: sonaban a placeholder. Una clave sin grabación
simplemente no suena, a propósito.

**Faltan 8.** Los dos primeros son de la lista original; los seis siguientes se
quedaron mudos al retirar los sintetizados.

| Fichero | Qué es | Se oye |
|---|---|---|
| `comun/golpe_fuerte.mp3` | impacto grande o crítico | mucho |
| `leproso/fauces.mp3` | dentellada, carne que se desgarra | mucho |
| `comun/card_hover.mp3` | pasar el ratón por una carta. Muy corto y muy suave | constantemente |
| `comun/card_pick.mp3` | agarrar una carta para arrastrarla | constantemente |
| `comun/heal.mp3` | curarse | medio |
| `comun/energia.mp3` | ganar energía | medio |
| `comun/simbiosis.mp3` | se dispara una cadena de simbiosis. Ascendente | poco, pero es un momento |
| `comun/ui_click.mp3` | pulsar un botón de menú | constantemente |

Mientras tanto, estos reutilizan un hermano en vez de callarse: rechazo usa
`sin_dedos`, estado genérico usa `pudredumbre`, hito usa `foil`, fin de turno usa
`carta_roba`, victoria usa `dedos`, crítico cae a `golpe` y fauces cae a `golpe`.

---

## TANDA 1 — lo imprescindible (18)

Estos son los que se oyen decenas de veces por combate o marcan un momento
estrella. Con estos el juego ya suena a juego.

### Comunes — `assets/sfx/comun/`

| Fichero | Qué es | Duración |
|---|---|---|
| `carta_juega.mp3` | soltar una carta sobre la mesa. **El sonido más repetido del juego** | 0,2 s |
| `carta_roba.mp3` | robar del mazo | 0,2 s |
| `bloqueo.mp3` | ganas bloqueo: algo se cierra y aguanta | 0,4 s |
| `golpe.mp3` | impacto normal | 0,3 s |
| `golpe_fuerte.mp3` | impacto grande o crítico | 0,5 s |
| `muerte.mp3` | cae un enemigo | 0,8 s |
| `amalgama.mp3` | **la forja**: dos cartas se funden en una. Es el momento estrella del juego, permítete 2-3 s | 2,5 s |
| `sacrificio.mp3` | el altar arde en mitad del combate | 1,2 s |
| `sello.mp3` | estampar un sello de lacre en una carta | 0,6 s |
| `foil.mp3` | la carta sube de peldaño y se vuelve brillante. Cristalino, corto | 0,7 s |

### La economía nueva — `assets/sfx/comun/`

| Fichero | Qué es | Duración |
|---|---|---|
| `dedos.mp3` | cobrar dedos al ganar un combate | 0,6 s |
| `compra.mp3` | comprar en la tienda | 0,5 s |
| `alquiler.mp3` | **te reclaman el alquiler del mazo al acabar la ronda.** Tenso, desagradable, que no apetezca oírlo | 1,0 s |
| `sin_dedos.mp3` | no te llega para pagar | 0,5 s |

### Uno por mazo, su golpe característico

| Fichero | Qué es |
|---|---|
| `leproso/fauces.mp3` | dentellada, carne que se desgarra |
| `leproso/pudredumbre.mp3` | el veneno mordiendo al final del turno |
| `burgues/moneda_vuela.mp3` | la moneda girando en el aire, antes de saberse el resultado |
| `burgues/deuda.mp3` | la deuda mordiendo: interés que corre |

---

## TANDA 2 — identidad por mazo (16)

Una por familia y por estado. Esto es lo que hace que los tres mazos suenen
distintos aunque hagan lo mismo.

### `assets/sfx/leproso/`

| Fichero | Qué es |
|---|---|
| `caparazon.mp3` | placa quitinosa que se cierra |
| `glandulas.mp3` | salpicadura ácida |
| `membranas.mp3` | aleteo húmedo (robar) |
| `campana.mp3` | la campana del leproso — ya tienes su ilustración |
| `lepra.mp3` | el contagio saltando a todo lo vivo |

### `assets/sfx/burgues/`

| Fichero | Qué es |
|---|---|
| `contrato.mp3` | mazo de subasta o lacre golpeando |
| `patrimonio.mp3` | caja fuerte cerrándose |
| `interes.mp3` | caja registradora / reloj que corre |
| `influencia.mp3` | susurro, el soborno |
| `moneda_cara.mp3` | ganas la tirada |
| `moneda_cruz.mp3` | la pierdes |
| `embargo.mp3` | te arrancan una carta del mazo |

### `assets/sfx/mago/`

Ya tienes los cuatro de lanzamiento. Faltan los de IMPACTO, que hoy suenan igual
que el lanzamiento y por eso los hechizos no rematan.

| Fichero | Qué es |
|---|---|
| `impacto_fuego.mp3` | la bola estalla contra el bicho |
| `impacto_escarcha.mp3` | el hielo revienta |
| `impacto_hierba.mp3` | la zarza prende |
| `impacto_arcano.mp3` | el glifo se cierra |

Sin usar todavía de los que ya diste: `chispa`, `light`, `aurora_boreal`. Dime a
qué los quieres atar o los asigno yo (mi apuesta: `chispa` para robar carta del
mago, `light` para el foil, `aurora_boreal` para la amalgama).

---

## TANDA 3 — la ordalía (3)

| Fichero | Qué es |
|---|---|
| `comun/ordalia_cerco.mp3` | el cerco cerrándose sobre la diana. Tensión creciente | 1,2 s |
| `comun/ordalia_ok.mp3` | acierto |
| `comun/ordalia_fallo.mp3` | fallo: pierdes el turno |
