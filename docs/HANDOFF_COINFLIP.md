# TRASPASO — mazo 2 · COIN-FLIP

Estado al cerrar la sesión del **27 jul 2026**. Todo el arte de manos está en disco y
recortado; **falta el código**. Esta nota existe para que la sesión siguiente pueda
arrancar sin releer nada.

---

## 1. Lo que YA está en disco

**Ocho manos del burgués**, recortadas al contenido, en `assets/hands/`:

| Fichero | Gesto | Para qué |
|---|---|---|
| `burgues_point.png` | índice arriba | reposo |
| `burgues_pinch.png` | pellizco | agarrar carta |
| `burgues_flip.png` | peineta | DAÑO |
| `burgues_ok.png` | el OK | DEFENSA · "trato hecho" |
| `burgues_coin.png` | moneda girando sobre el índice | **lanzar** |
| `burgues_catch.png` | puño cerrado, luz dorada entre los dedos | **la espera antes del resultado** |
| `burgues_rub.png` | frotar los dedos | dinero |
| `burgues_palm.png` | palma pidiendo | cobrar |

Originales sin recortar en `assets/hands/_raw/burgues/`.

**VFX del mazo** en `assets/cards/art/coinflip/vfx/`: `sello_deuda.png`,
`sello_embargo.png`, `vfx_oro_1.png` y `vfx_oro_2.png` (dos estallidos de oro para
mezclar o alternar; van con blend **aditivo**, su negro es el que desaparece).

**La MONEDA no está.** Ver §5.

---

## 2. El cambio de código que hay que hacer primero

`HandCursor.POSES` es hoy un **único diccionario para todos los personajes**, y la
"punta" —el punto que va bajo el ratón, y el pivote de giro y escala— está medida
sobre el recorte concreto de cada PNG. Las manos del burgués tienen otro encuadre
que las del leproso, así que **compartir POSES las descoloca del cursor**.

Hay que partirlo por personaje. Algo así:

```gdscript
const POSES := {
    "leproso": { "point": Vector2(0.348, 0.018), … },
    "burgues": { "point": Vector2(0.38, 0.015), … },
}
```

Y `setup(character)` elige el bloque. Es el mismo `character` que ya existe y que ya
construye la ruta `res://assets/hands/%s_%s.png`, así que **no hay que tocar nada
más**: en cuanto POSES sepa de personajes, `burgues` funciona entero.

### Puntas de partida, MEDIDAS PERO NO JUGADAS

Salen de una rejilla sobre el recorte, no de verlas seguir al ratón. Sirven para
arrancar; **hay que darles una pasada con el juego abierto**, que es la única forma
de saber si la mano se despega.

| Pose | Punta | Dónde cae |
|---|---|---|
| `point` | `(0.38, 0.015)` | yema del índice |
| `pinch` | `(0.44, 0.03)` | donde se tocan pulgar e índice |
| `flip` | `(0.55, 0.02)` | yema del corazón |
| `ok` | `(0.58, 0.015)` | el dedo más alto del abanico |
| `coin` | `(0.33, 0.21)` | **la yema, NO la moneda** — la moneda va por encima y es lo que sube el borde superior del recorte |
| `catch` | `(0.50, 0.04)` | alto del puño |
| `rub` | `(0.40, 0.03)` | las yemas que frotan |
| `palm` | `(0.45, 0.02)` | yema del corazón |

`coin` es la que más fácil se pone mal: su bounding box lo marca la moneda en el
aire, así que la punta cae bastante más abajo que en las demás. Si se copia el 0.02
de las otras, la mano se va al suelo.

---

## 3. La cadena de gestos del mazo

Ya existe y no hay que escribirla: `set_pose(gesto, true, actitud)` encadena gesto de
EFECTO → ACTITUD. Para COIN-FLIP la secuencia de una apuesta es

```
coin  (lanza)  →  catch  (el segundo de espera)  →  ok  o  flip
```

El `catch` es el frame que más paga: la dopamina está en la **anticipación
incierta**, no en el resultado. No comérselo por ir rápido.

---

## 4. Lo que pidió para la sesión siguiente

1. **Menú nuevo**, con **selección de mano/mazo**. Hoy `HandCursor.setup()` recibe
   `"leproso"` a pelo desde `combat_screen.gd`; tiene que venir de la partida.
2. **Implementar las manos** del burgués: §2 y luego jugar para ajustar puntas.
3. El mazo COIN-FLIP en sí —cartas, escalera, peldaños— **no está empezado**. El
   diseño acordado está en la memoria `symbiont-escalera-tiers` y el resumen es:
   familias CONTRATO (daño) · PATRIMONIO (bloqueo) · INTERÉS (estado) · INFLUENCIA
   (motor); escalera **DEUDA → MORA → EMBARGO**, donde DEUDA **crece** en vez de
   menguar (al revés que PUDREDUMBRE) y EMBARGO **quita cartas** — que es justo el
   agujero que él mismo señaló, *"nada te quita cartas"*.
4. El núcleo es **DOBLE O NADA**: al ganar la tirada puedes volver a lanzar. Perder
   no es "no pasa nada", te llevas la DEUDA acumulada — así una racha mala sigue
   siendo un evento y alimenta la escalera del propio mazo. **Nada de amañar el
   RNG**: la mitigación honesta es enseñar el lanzamiento, y por eso existe `catch`.

---

## 5. LA MONEDA — pendiente, y por qué

Es el único asset que falta y es el más visible del mazo: sale en cada tirada.

Las dos caras que se generaron el 27 jul **no se instalaron**. Eran un rostro con
kipá y rasgos caricaturizados en la cara, y una menorá en la cruz. Puestas como
moneda de un mazo cuyas mecánicas se llaman DEUDA, MORA y EMBARGO, el conjunto es el
tropo antisemita del "judío avaro", y eso no cambia por quién lo dibuje ni con qué
intención: quien juegue solo ve la moneda.

El recambio es el propio personaje del mazo, que es el que ya está dibujado de la
muñeca a los dedos — **el burgués**: chistera, papada, puro, monóculo. Es más gracioso
porque es el que se está retratando a sí mismo en su propia moneda, y encaja con el
sello de oro y el gemelo que llevan las ocho manos.

Prompts listos, `nano_banana`, **1:1**, cola común
*"Ink and wash with dense cross-hatching. Pure flat black background edge to edge.
No frame, no border, no text, no watermark."*

**`moneda_cara.png`**
> A thick gold coin seen face on, worn milled edge, struck in relief with the profile
> portrait of a fat wealthy industrialist: top hat, heavy jowls, monocle, thick
> moustache, a cigar clamped in his teeth. Smug. Ring of stamped letters around the
> rim. Warm gold against bone.

**`moneda_cruz.png`**
> The reverse of the same gold coin: struck in relief with a pair of crossed cigars
> over a fat money bag, a milled edge and a ring of stamped letters. Clearly the
> other face of the same coin.

**`moneda_canto.png`**
> The same gold coin seen edge on, a narrow milled band, almost a line.

Van a `assets/cards/art/coinflip/vfx/`.
