# Biblioteca — arte generado que NO está en uso

Piezas ya generadas en Higgsfield que **no ocupan ningún hueco del juego**. Están
aquí para no volver a generarlas: valen para los peldaños que faltan del LEPROSO o
para el mazo siguiente.

Son los originales tal cual salieron, sin recortar. El pipeline para usar una es el
de siempre: `rembg` → `scripts/crop_alpha.gd` → copiar al hueco.

**`rembg` revienta con "bad allocation" en imágenes grandes aunque sobre RAM.** No
es memoria del sistema, es una tormenta de hilos de OpenBLAS. Se arregla poniendo
`OMP_NUM_THREADS=1` y `OPENBLAS_NUM_THREADS=1` antes de llamarlo.

## Qué hay

| Fichero | Qué es | Estado |
|---|---|---|
| `00_fauces_rojas.png` | fauces rojas abiertas, muy saturadas | **usada** → `aberracion/2+2/fauces` |
| `01_mano_ok_cobre.png` | mano en OK, cobre | **usada** → `ascenso/2+1/membranas` |
| `02_ala_turquesa.png` | ala de murciélago turquesa | **usada** → `ascenso/1+1/membranas` |
| `03_bola_verde_reventando.png` | bola verde reventando en esporas | **usada** → `ascenso/1+2/glandulas` |
| `04_sello_lacre_vela.png` | sello de lacre rojo junto a una vela | libre — es un SELLO, no arte de carta |
| `05_larva_dentada.png` | larva anillada con boca dentada | **usada** → `ascenso/1+1/fauces` |
| `06_escarabajo_blanco.png` | escarabajo pálido de placas | **usada** → `ascenso/2+1/caparazon` |
| `07_marco_carta_a.png` | MARCO de carta, hueso y ventanas negras | libre — es UI, no ilustración |
| `08_caracol_agrietado.png` | caracol de concha agrietada, antenas con luz | **usada** → `ascenso/1+1/caparazon` |
| `09_mano_ok_hueso.png` | mano en OK, hueso, con brillo al pie | libre — variante de la pose `ok` |
| `10_marco_carta_b.png` | MARCO de carta, otra talla | libre — es UI, no ilustración |

## Lo que NO está aquí, y por qué

La cuenta tiene **~305 imágenes** y solo se pudieron bajar las **100 más recientes**:
`higgsfield generate list` no expone cursor ni offset, y el MCP sí pagina pero
devuelve el prompt entero de cada generación. Ir al API por debajo lo bloquea —con
razón— el invariante de seguridad inward-only.

De esas 100, **82 ya estaban aplicadas** en el juego. Estas 11 eran todo lo libre.
Los 17 peldaños que siguen sin arte propio salen con la ilustración de su principal,
que es el comportamiento correcto y no se ve roto.
