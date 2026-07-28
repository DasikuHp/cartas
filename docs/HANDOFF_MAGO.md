# TRASPASO — mazo 3 · EL MAGO

Estado al cerrar la sesión del **28 jul 2026**. Las manos básicas están en el
juego; **el mazo y las animaciones los hace el usuario** — este documento deja
ordenado lo que hay, lo que pido, y dónde encaja cada cosa cuando llegue.

---

## 1. Lo que YA está en el juego

**Cuatro manos básicas** recortadas e instaladas en `assets/hands/`
(originales en `assets/hands/_raw/mago/`):

| Fichero | Gesto | Punta medida |
|---|---|---|
| `mago_point.png` | índice arriba (garra) | `(0.355, 0.052)` |
| `mago_pinch.png` | pinza de garras | `(0.16, 0.13)` |
| `mago_flip.png` | peineta | `(0.554, 0.037)` |
| `mago_ok.png` | el OK | `(0.472, 0.046)` |

`HandCursor.POSES["mago"]` ya existe con esas puntas (medidas con
`scripts/hand_poses_shots.gd -- mago`; darles la pasada final jugando).

**El carrusel ya lo enseña**: `menu_mago.png` instalado y EL MAGO aparece como
tercera pareja con la placa "EL MAGO — SIN MAZO AÚN". Elegirlo sacude la placa
y no arranca: cuando exista su mazo, poner `playable: true` en
`HandSelectScreen.CHARACTERS` y listo — no hay que tocar nada más del menú.

**La energía ya lo cuenta**: su brazo es el tercero del HUD
(`assets/ui/energia/brazo_mago.png`).

## 2. El sistema de animaciones por tirada (ya demostrado, listo para clonar)

La MONEDA del burgués es el patrón: un asset dibujado vuela desde la mano
(`Vfx.coin_toss`: arco + giro), y el resultado estampa otro asset (estallido
aditivo al ganar, sello al perder). **Para el mago se clona ese patrón por
ELEMENTO**: la mano temática lanza, el proyectil vuela hasta el enemigo, el
impacto revienta en aditivo. Nada de pintar por código sobre el arte de la
mano — el tema va DENTRO del dibujo, siempre.

Cadena prevista de una carta elemental (cuando exista el mazo):
```
cast_<elemento> (la mano con el tema)  →  proyectil en vuelo  →  impacto aditivo
→  peineta (daño) | OK (defensa)
```

## 3. LOS PEDIDOS DE ARTE — lo que necesito de ti, por elemento

Elementos iniciales: **FUEGO · ESCARCHA · HIERBA VENENOSA** (los tuyos; añade
los que quieras con el mismo molde). Todo sobre **negro puro de borde a
borde, sin marco, sin texto, sin marca de agua**, con tu referencia del mago
adjunta para que la piel azul, las garras doradas, la capa violeta y la
estrella no se muevan. Nombres de fichero EXACTOS — el código los buscará así
en `assets/cards/art/mago/vfx/` y `assets/hands/`:

### Por cada elemento (ejemplo con FUEGO):

1. **`mago_cast_fuego.png`** — 9:16, como las manos. La MISMA mano del mago
   con la palma abierta hacia delante, lanzando: el fuego naciendo DENTRO del
   dibujo (llamas entre las garras, brasas en el pelaje). Misma muñeca con
   capa y estrella, para que encaje con las demás poses.
2. **`vfx_bola_fuego_1.png`** — 1:1. La bola de fuego SUELTA, compacta,
   recién nacida. Sin mano, sin fondo: solo el proyectil sobre negro.
3. **`vfx_bola_fuego_2.png`** — 1:1. La misma bola ESTIRADA por la velocidad,
   con cola. Es el frame de vuelo; el código alterna 1↔2 mientras viaja.
4. **`vfx_impacto_fuego.png`** — 1:1. El estallido al golpear, pensado para
   blend ADITIVO: llama y chispas LUMINOSAS sobre negro puro (el negro no
   dibuja, como `vfx_oro`). Cuanto más brille, mejor revienta.
5. *(opcional)* **`sello_quemadura.png`** — si el elemento deja estado, su
   sello estampable (como `sello_deuda` del burgués).

### Los mismos cinco para:
- **ESCARCHA** → `mago_cast_escarcha`, `vfx_bola_escarcha_1/2`,
  `vfx_impacto_escarcha`, *(opc.)* `sello_congelado`.
- **HIERBA VENENOSA** → `mago_cast_hierba`, `vfx_bola_hierba_1/2`,
  `vfx_impacto_hierba`, *(opc.)* `sello_enredado`.

### Y cuando diseñes el mazo, recuerda las FUSIONES
Todo se fusiona y llega a algún punto (tu norma). Los pares elementales
pedirán su propio juego de 4-5 piezas cada uno cuando existan sus cartas:
fuego+escarcha, fuego+hierba, escarcha+hierba — no los generes aún, primero
el mazo.

## 4. Reglas del pipeline (las de siempre, para no pisar trampas)

- `rembg` con entrada y salida DISTINTAS (el mismo path trunca la entrada).
- `OMP_NUM_THREADS=1 OPENBLAS_NUM_THREADS=1` antes de rembg.
- `crop_alpha.gd` sobre carpeta aparte, NUNCA sobre carpetas ya ajustadas.
- Los impactos aditivos NO se recortan con rembg: su negro es el que
  desaparece con el blend, van tal cual.
- Emparejar generaciones por TEXTO del prompt, nunca por fecha.

## 5. Lo que queda (orden sugerido para la sesión del mazo)

1. Tú: generar los pedidos del §3 y el diseño del mazo (cartas, escalera
   elemental, qué estado deja cada elemento).
2. Código: `Vfx.projectile()` generalizando `coin_toss` (frames 1↔2 + arco
   hasta el enemigo + impacto aditivo en el golpe), `EFFECT_POSE["mago"]`
   (op/power → cast_<elemento>), cards.json con `deck: "mago"`, STARTER,
   `playable: true`, marco del mago (falta generar `frame_mago.png` — mismo
   formato de dos ventanas que los otros dos) y sus zonas en
   `CardView.ZONES`.
3. Puntas de `cast_*` con el harness, como siempre.
