# PLAN — animaciones del MAGO (multi-frame, estilo moneda)

Preparado el 28 jul 2026 para ejecutar EN SESIÓN LIMPIA. Objetivo del usuario,
literal: animaciones como la de la moneda del burgués — VARIOS FRAMES por
animación, llamativas, para CADA carta/hechizo/elemento. Nada de un PNG suelto
con partículas encima: secuencias dibujadas que el código compone.

## 0. Estado real al escribir esto

- **La baraja del mago YA JUEGA** (commit `1eb9ffb`): 29 cartas deck "mago"
  (fuego/escarcha/hierba/arcano), powers QUEMADURA (muerde y mengua) y ENREDO
  (muerde, no decae), STARTER_MAGO, botín filtrado, jugable en el carrusel.
  Suite VERDE 129/2172. NO tocar el diseño de cartas: está cerrado y testeado.
- **Las 4 manos básicas** del mago instaladas con puntas medidas
  (`POSES["mago"]`), y `react_to_card` ya elige `cast_<familia>` si el PNG
  existe (check-first) — los casts entran SOLOS al instalarse.
- **`Vfx.projectile` v1** existe: vuela una esfera placeholder de la mano al
  enemigo con impacto de partículas. ES LO QUE HAY QUE SUSTITUIR por
  secuencias de arte ("queda medio cutre solo con partículas" — el usuario).
- **3 CASTS YA GENERADOS AYER** en su cuenta de Higgsfield (web, unlimited),
  SIN descargar: mano-fuego (bola naciendo en la palma), mano-escarcha
  (cristal), mano-hierba (zarcillos). Palma al frente, capa violeta, slime con
  sombrero — estilo clavado. Son el frame 1 de cada cast.
- **La automatización de Chrome FUNCIONA** (probada ayer): higgsfield.ai/image,
  Nano Banana, toggle Unlimited ON (relax, gratis), referencia por
  `file_upload` (solo rutas del repo — Downloads NO está compartida), aspecto
  en el menú, hasta 8 generaciones en vuelo. OJO: un batch largo fue cortado
  por el clasificador — usar batches CORTOS (4-6 acciones) y reintentar.
- La moneda del burgués es el patrón de referencia en código:
  `Vfx.coin_toss` (frames + arco + escala X) / `_coin_win` (estallido aditivo)
  / `_coin_lose` (sello estampado con TRANS_BACK).

## 1. El sistema: cada hechizo = SECUENCIA de 3 actos

```
ACTO 1 — LA MANO (2 frames + humo):   cast_X_1 (nace) → cast_X_2 (crece/suelta)
ACTO 2 — EL PROYECTIL (3 frames):     bola_X_1 (nacer) ↔ bola_X_2 (vuelo) → bola_X_3 (pre-estallido)
ACTO 3 — EL GOLPE (2 frames + sello): impacto_X_1 (revienta) → impacto_X_2 (disipa) → sello de estado
                                       → y la PEINETA (la actitud llega al impactar, no antes)
```

La cadena de poses ya existe (`set_pose_chain`), el vuelo con frames alternos
ya existe (moneda), el estallido aditivo ya existe (vfx_oro), el sello
estampado ya existe (sello_deuda). La sesión nueva COMPONE, no inventa.

## 2. PEDIDOS DE ARTE (generar con Chrome + Nano Banana, Unlimited ON)

Reglas duras: usar bien las referencias — los frames 2/3 de una mano usan de
referencia EL FRAME 1 generado (no la foto base), para que la mano no se mueva
entre frames; los props van SIN referencia de mano (o la mete en la bola);
emparejar por TEXTO del prompt, nunca por fecha; negro puro, sin marco/texto.

### A. Descargar lo de ayer (3): los cast_*_1
En higgsfield.ai → Assets/historial. Guardar como `mago_cast_fuego.png`,
`mago_cast_escarcha.png`, `mago_cast_hierba.png`.
DESCARGAS: caen en Downloads (no compartida) — pedirle `/add-dir` de la
carpeta de descargas al arrancar la sesión, o que las mueva él a
`E:\sym\cartas\incoming\`.

### B. Frames 2 de mano (3 gen): referencia = su cast_1 correspondiente
> Follow the exact same hand, pose, framing and style as the reference. The
> only change: the <fireball/ice shard/vine tangle> has GROWN LARGE and is
> LIFTING OFF the palm, fingers straining, <element> light flooding the fur.
> Everything else identical. Pure flat black background edge to edge. No
> frame, no border, no text, no watermark.  — 9:16

### C. Proyectiles (9 gen, 1:1, SIN referencia)
Por elemento, 3 frames: nacer compacto / vuelo estirado con cola / hinchado a
punto de reventar. Prompt base:
> Game VFX prop, painterly saturated illustration with thick inked outlines:
> <FRAME>. Alone, no hand, no character. Pure flat black background edge to
> edge. No frame, no border, no text, no watermark.
- fuego: molten orange fireball / comet with flame tail / swollen white-hot about to burst
- escarcha: jagged pale-blue ice cluster / ice dart with snow trail / fracturing crystal flashing
- hierba: coiled thorn-vine ball / whipping tendrils in flight / vines bursting open

### D. Impactos (6 gen, 1:1, SIN referencia, PENSADOS PARA ADITIVO)
2 frames por elemento: estallido radial luminoso / disipación (brasas
cayendo, nieve asentándose, esporas flotando). "all LUMINOUS against pure
black (the black must stay pure black, additive blend)". NO pasan por rembg.

### E. Sellos de estado (3 gen, 1:1): quemadura / congelado / enredado
Estampa sin letras (sol chamuscado ardiente / copo en anillo de hielo / nudo
de espinas), como sello_deuda. Se estampan sobre el enemigo al aplicar el power.

### F. Arcano (3 gen): cast_arcano (mano con runas violetas girando en la
palma, ref = foto base de la mano) + glifo_arcano_1/2 (círculo de runas
aditivo, quieto/estallando) — para robo y energía, que no viajan.

### G. Marco y menú (2 gen)
- `frame_mago.png` (3:4, ref = `assets/cards/frame_burgues.png`): mismo layout
  EXACTO de dos ventanas opacas, pero azul profundo y violeta, esquinas con
  estrellas doradas y garras. Medir sus zonas para `CardView.ZONES["mago"]`.
- `menu_mago` nuevo (ref = `assets/hands/menu/menu_mago.png`): la misma pareja
  con ANTEBRAZO LARGO y capa colgando (petición pendiente del carrusel).

Total ≈ 29 generaciones + margen de repeticiones. Todo Unlimited (gratis);
máximo 8 en vuelo a la vez.

## 3. CÓDIGO (después del arte, en este orden)

1. **Pipeline**: rembg (entrada≠salida, threads=1) + crop_alpha en carpeta
   aparte para manos/props/sellos/marco. Los IMPACTOS ADITIVOS NO SE RECORTAN
   (su negro es el que desaparece). Instalar: manos → `assets/hands/`,
   props → `assets/cards/art/mago/vfx/`, marco → `assets/cards/`.
2. **`Vfx.projectile` v2**: nacer (bola_1 creciendo en la mano 0.12s) → vuelo
   (bola_1↔bola_2 alternando, arco, rotación al vector) → llegada (bola_3 un
   frame) → impacto_1 aditivo con escala TRANS_BACK → impacto_2 disipando +
   partículas del color. Firma igual (devuelve Tween) — el hook del
   combat_screen ya espera el vuelo.
3. **Cadena de mano**: para carta elemental con objetivo:
   `set_pose_chain(["cast_X", "cast_X_2"])` al jugarla; la PEINETA/OK llega
   cuando el proyectil IMPACTA (callback del tween), no antes — igual que la
   moneda pone la actitud al caer. Skills sin objetivo (bloqueo escarcha): el
   impacto se dibuja sobre la barra de vida propia.
4. **Sellos de estado**: en `anim_director._power`, si el power es
   quemadura/enredo(/congelado futuro) y su sello PNG existe → estamparlo
   sobre el enemigo (clonar `_coin_lose`), además del número.
5. **Glifo arcano**: cartas de arcano (robo/energía) → cast_arcano + glifo
   girando/estallando sobre la mano (aditivo, sin viaje).
6. **Puntas**: `scripts/hand_poses_shots.gd -- mago` para TODOS los cast
   (ahora placeholder 0.5,0.5) e iterar hasta clavar.
7. **Marco**: `CardView.FRAME/ZONES["mago"]` con zonas medidas sobre el PNG;
   captura de mano de cartas para verificar.
8. **Probe + capturas**: extender `coinflip_flow_probe` — secuencia completa
   fuego (cast→bola→impacto→peineta) en 4-5 shots. Suite entera + commit por
   fases (regla debug).

## 4. Trampas ya pisadas (no repetir)

- Batch de Chrome largo → lo corta el clasificador. Batches de 4-6 acciones.
- `file_upload` solo lee rutas del repo/compartidas — las referencias SIEMPRE
  desde `E:\sym\cartas\...`, nunca desde Downloads sin `/add-dir`.
- `rembg i X X` trunca la entrada. `OMP/OPENBLAS_NUM_THREADS=1`.
- No recortar por lote carpetas ya ajustadas (mueve pivotes).
- El goal es ESTÉTICA Y COHERENCIA: si un frame sale fuera de estilo, se
  repite con mejor referencia — no se instala "para avanzar". Una muestra,
  enseñar, y luego la tanda (norma de preguntar-antes-de-gastar).
- La MONEDA del burgués sigue en disco neutro a propósito (ver comentario en
  `vfx.gd`): no recablear por nombre de fichero.

## 5. Qué NO hace la sesión de animaciones

Ni cartas nuevas, ni balance, ni peldaños de fusión del mago, ni fondos
(encargo aparte pendiente), ni tocar los otros dos mazos. Solo arte + las
piezas de composición listadas.
