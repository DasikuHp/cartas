# LIBRES — arte generado que no pertenece a ningún mazo

Piezas ya generadas en Higgsfield que **no ocupan ningún hueco del juego**. Están
aquí para no volver a generarlas: valen para el mazo siguiente o para lo que salga.

Esta carpeta es **compartida entre mazos**. El arte que sí pertenece a uno vive en
`assets/cards/art/<mazo>/` — hoy solo `leproso/`, con su `INDICE.md`.

Son los originales tal cual salieron, sin recortar. Para usar una: `rembg` →
`scripts/crop_alpha.gd` → copiar al hueco del mazo que toque.

## Qué queda libre

| Fichero | Qué es | Por qué sigue libre |
|---|---|---|
| `04_sello_lacre_vela.png` | sello de lacre rojo junto a una vela | es un **sello**, no ilustración de carta |
| `07_marco_carta_a.png` | marco de carta, hueso y ventanas negras | es **UI**: sustituiría al marco Kenney, no va en la ventana de arte |
| `09_mano_ok_hueso.png` | mano en OK, hueso, con brillo al pie | variante de la pose `ok` del cursor |
| `10_marco_carta_b.png` | marco de carta, otra talla | ídem `07` |

Las otras siete que hubo aquí ya están colocadas en EL LEPROSO; sus originales se
fueron con el mazo, a `leproso/fusion/_raw/`.

## Dos trampas del pipeline

**`rembg` revienta con "bad allocation" en imágenes grandes aunque sobre RAM.** No es
memoria del sistema: es una tormenta de hilos de OpenBLAS. Se arregla con
`OMP_NUM_THREADS=1` y `OPENBLAS_NUM_THREADS=1`. Y falla **en silencio** —escribe un
PNG de 0 bytes—, así que hay que comprobar el TAMAÑO del resultado, no que el
fichero exista.

**Emparejar generaciones con huecos: por TEXTO DEL PROMPT, nunca por fecha.** Un
mismo prompt se lanza varias veces hasta que sale bien, y por fecha se cruzan. Con
la lista ordenada de nuevo a viejo, la primera coincidencia de texto es el último
intento, que es el bueno.

`higgsfield generate list` topa en 100 por página y no expone cursor ni offset; el
MCP `show_generations` sí pagina pero devuelve el prompt entero de cada generación.
