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
