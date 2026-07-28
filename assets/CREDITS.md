# CREDITS — atribución de assets

## Kenney (CC0 1.0 — dominio público, atribución no requerida pero merecida)
Todos los packs de [kenney.nl](https://kenney.nl), licencia CC0 (ver `License.txt` en cada carpeta):
- `kenney/monster-builder/` — Monster Builder Pack (partes de criatura intercambiables).
- `kenney/ui-pack/` — UI Pack (paneles/botones 9-slice, variante gris tintable).
- `kenney/boardgame-pack/` — Boardgame Pack (solo `Cards/`: marcos y dorsos de carta).
- `kenney/board-game-icons/` — Board Game Icons (64px).
- `kenney/interface-sounds/` — Interface Sounds (100 OGG).
- `kenney/ui-audio/` — UI Audio (50 OGG).
Poda deliberada: se conservan solo PNG por defecto / OGG + licencia; vectores, spritesheets
y variantes duplicadas se descartaron para mantener el repo ligero.

## game-icons.net (CC BY 3.0 — atribución OBLIGATORIA)
Iconos SVG de [game-icons.net](https://game-icons.net), licencia
[CC BY 3.0](https://creativecommons.org/licenses/by/3.0/), organizados por autor
(carpeta = autor). Atribución requerida en los créditos del juego:

> Icons made by Lorc, Skoll, Zeromancer, Faithtoken, Delapouite and sbed.
> Available on https://game-icons.net

- `game-icons/lorc/` — crossed-swords, checked-shield, poison-gas, spiked-shell,
  lightning-arc, dna1, turtle-shell, acid-blob, bat-wing, hourglass, dripping-goo, mite (Lorc).
- `game-icons/skoll/` — fangs (Skoll).
- `game-icons/zeromancer/` — heart-plus (Zeromancer).
- `game-icons/faithtoken/` — card-draw (Faithtoken).
- `game-icons/delapouite/` — card-burn (Delapouite).
- `game-icons/sbed/` — regeneration, hive (sbed).

## Tipografía (SIL OFL 1.1 — ver OFL.txt en cada carpeta)
- `fonts/cinzel/Cinzel[wght].ttf` — Cinzel (Natanael Gama). Títulos y números.
- `fonts/alegreya/Alegreya[wght].ttf` + Italic — Alegreya (Juan Pablo del Peral / Huerta
  Tipográfica). Texto de reglas de carta.
Fuente de descarga: repo oficial [google/fonts](https://github.com/google/fonts) (ofl/).

## Arte IA (`ai/`)
Generado el 2026-07-26 vía Higgsfield con **GPT Image 2** (calidad low, 1k — el tier más
económico: 0,5 créditos/imagen, 4,5 créditos en total). Sin texto incrustado: todo texto lo
renderiza la UI (ART_DIRECTION.md). Prompt base común: *"dark organic … concept art,
bioluminescent purple (#7a4b8f) and bile-green (#4b8f7a) palette, dark outline, painterly,
plain dark violet background (#1a1423), no text, no watermark"*.

| Fichero | Pieza |
|---|---|
| `bg_cienaga.png` | Fondo de bioma: ciénaga (16:9) |
| `bg_cueva_quitinosa.png` | Fondo de bioma: cueva quitinosa (16:9) |
| `bg_nido.png` | Fondo de bioma: nido / sala del jefe (16:9) |
| `chasis_simbionte.png` | Chasis de la criatura del jugador, pose idle (con slots visibles) |
| `boss_colmena_alfa.png` | Retrato del jefe Colmena Alfa |
| `enemy_larva.png` / `enemy_polilla.png` / `enemy_hongo.png` / `enemy_mantis.png` | Retratos de enemigos |

Estas piezas son provisionales de calidad media: las definitivas se harán con
Blender/Meshy en el PC (ver `PENDING.md`).

## Arte IA — segunda tanda (`cards/art/`, `seals/`)
Generado el 2026-07-27 vía Higgsfield con **Nano Banana** (`nano_banana`, 1 crédito
por imagen a 1k). Toda la tanda sale de UNA maestra pasada como referencia
(`medias[].role = "image_references"`), que es lo que garantiza que sean la misma
mano y no treinta estilos. Post-proceso obligatorio: `rembg` para el alfa y
`scripts/crop_alpha.gd` para recortar al bounding box de contenido — sin eso las
piezas quedan con aire y se colocan por la caja en vez de por el cuerpo.

| Carpeta | Piezas | Maestra |
|---|---|---|
| `cards/art/card_*.png` | 27 ilustraciones, una por plantilla de carta | `card_zarpazo` (la mano leprosa en garra) |
| `cards/art/campana.png` | La campana del leproso — el pulso del ritmo | misma |
| `seals/*.png` | 7 sigilos de sello: lacre sobre astilla de hueso | `sanguijuela` |

Prompt base de las cartas: *"Dark macabre gothic illustration for a horror card
game. […] Desaturated bone-white and ash-grey palette with sickly amber
highlights and deep cold shadows. Ink wash with etching crosshatch texture,
hand-drawn, painterly not photographic. Tim Burton silhouette. Pure flat black
background edge to edge. NO paper border, NO frame, no text, no watermark."*

Los originales sin recortar se conservan en `_raw/` de cada carpeta.

## Arte IA — tercera tanda: COLOR POR FAMILIA (`cards/art/fusion/`, `hands/`)
Generado el 2026-07-27 con `nano_banana`. Aquí se rompe a propósito la paleta
única de hueso y ceniza: **cada familia tiene su color**, y una fusión se pinta
con el color de su PRINCIPAL y acentos del absorbido, así que el par se lee de un
vistazo antes que el texto.

| Familia | Paleta | Maestra |
|---|---|---|
| fauces | carmesí y carmín | mandíbula de colmillos |
| caparazón | ocre, naranja quemado y ámbar viejo | placa de costras y cuerno |
| glándulas | verde ácido y azufre | glándula reventando |
| membranas | turquesa frío y azul pizarra | membrana entre huesos |

Y el brazo del tenedor cambia el trato del color, no solo el motivo:
**ascenso** los dos colores en armonía · **aberración** los dos chocando,
sobresaturados, con violeta magullado donde se tocan · **vestigio** el color casi
drenado, ceniza con un fantasma de la familia.

36 fusiones (16 ascenso + 16 aberración + 4 vestigios) y 7 gestos de mano nuevos
(garra, goteo, palma, cuenco, llamada, puño, injerto), estos últimos referenciando
la mano maestra para que sea la MISMA mano que las cuatro poses originales.

**Retirados:** `leproso_claw.png` (garra, daño) y `leproso_palm.png` (palma,
bloqueo). Repetían lo que ya dicen la peineta y el OK, y un gesto que dice lo
mismo que otro no está integrado, está de más. Daño y defensa vuelven a leerse
solo por la actitud.

### Manos temáticas (`hands/_tematicas/`)
El estado de la carta va DENTRO del dibujo, no en un VFX por código: se referencia
el job de la pose ya existente y se pide que cambie solo la carne.
`leproso_drip_veneno.png` —la misma mano en goteo, con las grietas verdes
brillando por dentro— **ya no es una muestra: es la pose `drip`**, y solo sale
cuando la carta echa veneno de verdad. Faltan las variantes de cuenco, llamada,
puño e injerto.

## Shaders (fórmulas)
- flash_white.gdshader sigue la fórmula estándar de flash por mezcla, tomada de
  GODOT-VFX-LIBRARY (haowg, MIT, https://github.com/haowg/GODOT-VFX-LIBRARY),
  reescrita para este proyecto. El filtro CRT es propio.
