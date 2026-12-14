<div align="center">
  <h1>SYMBIONT</h1>
  <p>Un deckbuilder roguelike donde pagas tus cartas con dedos, las fusionas entre sí y te enfrentas a un bestiario que aprende cómo juegas.</p>

  <p>
    <img alt="Godot 4" src="https://img.shields.io/badge/Godot_4-478CBF?style=for-the-badge&logo=godotengine&logoColor=white">
    <img alt="GDScript" src="https://img.shields.io/badge/GDScript-355570?style=for-the-badge&logo=godotengine&logoColor=white">
    <img alt="Datos en JSON" src="https://img.shields.io/badge/JSON-000000?style=for-the-badge&logo=json&logoColor=white">
    <img alt="Node.js" src="https://img.shields.io/badge/Node.js-339933?style=for-the-badge&logo=nodedotjs&logoColor=white">
  </p>
  <p>
    <img alt="201 tests en verde" src="https://img.shields.io/badge/tests-201_en_verde-brightgreen">
    <img alt="Sin addons" src="https://img.shields.io/badge/addons-0-blue">
    <img alt="Todos los derechos reservados" src="https://img.shields.io/badge/licencia-todos_los_derechos_reservados-red">
  </p>
</div>

La mecánica de base es la de *Slay the Spire*: robas cartas, gastas energía y ves lo que el enemigo va a hacer antes de que lo haga. Lo que cambia es todo lo de alrededor. Eliges una mano (leproso, burgués o mago), empiezas con **tres cartas fiadas** que te cobran alquiler en dedos y construyes el resto del mazo comprando y fusionando.

Toda la lógica está en `src/core/` como clases `RefCounted` sin nodos: se ejecuta y se prueba sin abrir el editor. Las cartas, los enemigos y las fusiones son datos en `data/*.json`.

![Combate del burgués](docs/media/combate.gif)

<sub>El burgués en combate, grabado dentro del juego por un guion. <a href="docs/media/gameplay.mp4">Vídeo completo con sonido (1 min)</a>: elegir mano, tutorial, combate, tienda y cámara de fusión.</sub>

## Qué hace

| 1. Elegir mano | 2. Combatir |
| :---: | :---: |
| <img src="docs/shots/flow_hand_select.png" width="420"> | <img src="docs/shots/flow_combat_burgues_coin.png" width="420"> |
| La mano es el personaje y decide el mazo entero. | El burgués tira una moneda en cada ataque: cara, el golpe vale doble; cruz, se apunta 1 de deuda. |

| 3. Comprar | 4. Fusionar |
| :---: | :---: |
| <img src="docs/shots/draft_tendero.png" width="420"> | <img src="docs/shots/fusion.png" width="420"> |
| Tras cada victoria: sellos, cartas mejoradas o el plasma que abre la cámara. El tendero fía, pero cobra cada ronda. | Dos cartas entran y sale una. La primera manda, así que A+B y B+A dan cartas distintas. |

### Las tres manos

| Mano | Verbo | Cómo juega |
| :--- | :--- | :--- |
| Leproso | Pudrir | Envenena. Sus cartas fuertes cuestan 1 de energía menos a cambio de 3 de vida máxima, para siempre. |
| Burgués | Apostar y endeudarse | Cada ataque tira moneda. La deuda crece sola, y con **La Hipoteca** se la cuelgas entera al enemigo. |
| Mago | Explotar la grieta | Cada enemigo teme a un elemento. Golpearle con él atraviesa el bloqueo. |

## La fusión

Cualquier carta se fusiona con cualquier otra de su mazo, en cualquier peldaño. El peldaño (altura y familia de la carta principal) da el esqueleto: coste, arte y efectos. La carta absorbida deja su **firma**, que es su efecto dominante a la mitad, y su nombre se pega detrás: `Boca Podrida · Dentellada+Miasma`.

De los **2274 pares ordenados** que caben dentro de un mazo salen **2219 cartas distintas**, y ninguno devuelve a uno de sus padres. Lo comprueba `scripts/fusion_matrix_probe.gd`.

Se puede fundir en dos sitios:

- **El altar**, en mitad del combate: cuesta 1 de energía y la carta nacida se consume al jugarla.
- **La cámara**, entre combates: cuesta 1 de plasma y la carta se queda en el mazo.

Los **sellos** se pegan a una carta concreta, cambian cómo funciona y sobreviven a la fusión: lo nacido hereda los de sus dos padres.

## Un bestiario que aprende

Todos los enemigos comparten **un solo cerebro**; lo único propio de cada uno son las armas que tiene. La memoria se guarda por táctica y no por bicho, así que lo que aprende la larva del primer combate lo sabe el jefe.

Cada turno puntúa cada arma con cuatro preguntas y tira una ruleta:

| Factor | Pregunta |
| :--- | :--- |
| Peso | ¿Quién es este bicho? |
| Mano | ¿Qué vas a poder hacer este turno? Mira tus cartas y tu energía. |
| Contra | ¿Con qué personaje juegas? |
| Memoria | ¿Qué te ha dolido antes? |

Sí, te mira las cartas, y es a propósito. Lo que aprende se guarda aparte de la partida, por personaje, y sobrevive a tu muerte. Aprende despacio (media móvil, α = 0,08) y con topes, para que dos malas partidas no lo conviertan en un martillo de un solo golpe.

## La run y la espiral

Un acto son seis nodos: tres combates, una élite, un descanso y el jefe. Ganarlo no acaba la partida: das otra **vuelta** con el mismo mazo y una regla nueva en contra, que se suma a las anteriores.

| Regla | Qué hace |
| :--- | :--- |
| La Vigilia | Empiezas cada combate con una ordalía, una prueba de pulso: si fallas, pierdes el turno. |
| El Enjambre | Los combates normales vienen de dos en dos. |
| La Mordaza | Entras con un tipo de carta sellado. |
| La Usura | Robas una carta menos. |

Los precios también suben con cada vuelta.

## Cómo funciona por dentro

```mermaid
flowchart LR
    DATA[(data/*.json<br/>cartas, peldaños,<br/>enemigos)] --> CORE
    subgraph CORE[src/core: sin nodos]
        RUN[run_state.gd<br/>run y economía] --> ENG[combat_engine.gd]
        ENG --> Q[action_queue.gd]
        BRAIN[enemy_brain.gd] --> ENG
    end
    UI[src/ui<br/>pantallas y animación] -->|jugadas| ENG
    ENG -.->|eventos| UI
    RUN --> SAVE[(user://<br/>partida y cerebro)]
```

**La cola.** Nada se resuelve en el sitio: cada golpe, estado o reacción se encola y se vacía en orden. Así la interfaz puede reproducir la cascada paso a paso.

**Azar separado.** `rng_service.gd` tiene un flujo por uso (combate, botín, presentación, IA). Que el enemigo piense no cambia las cartas que vas a robar.

**Sonido sustituible.** Cada sonido tiene una lista de candidatos y suena el primero que existe en disco: añadir un fichero cambia el sonido sin tocar código.

## Estructura del proyecto

```
data/       cartas, peldaños de fusión, enemigos y encuentros, en JSON
src/core/   lógica pura: combate, cola, poderes, fusión, run, cerebro, guardado
src/ui/     pantallas y widgets; fx/ tiene animación, sonido y shaders
scenes/     main.tscn
tests/      suite propia; run_tests.gd es el runner
scripts/    validador de datos, sondas y utilidades de imagen
docs/       GDD, mazos, mecánicas, estado y capturas
assets/     arte, fuentes y sonidos
```

## Probarlo en local

Hace falta Godot 4. El proyecto declara 4.6, y los tests de abajo se han pasado con 4.7.2.

```bash
git clone https://github.com/DasikuHp/cartas.git
cd cartas
godot --headless --path . --import   # solo la primera vez
godot --path .
```

## Tests

```bash
godot --headless --path . -s res://tests/run_tests.gd   # la suite
node scripts/validate_data.mjs                          # datos y balance
```

Con Godot 4.7.2: **201 tests, 9824 asserts** en verde. Incluyen actos completos jugados por un bot determinista con los tres personajes.

Un error de ejecución en GDScript corta la función sin lanzar excepción, así que conviene comprobar además que la salida no contiene `SCRIPT ERROR`.

## Limitaciones

- El contenido de fusión reutiliza ilustraciones que ya existen en cada mazo: no hay arte propio para las cartas nacidas.
- Algunos sonidos son provisionales.
- Está pensado para ratón y pantalla 16:9.
- El sello Grieta aplica Pudredumbre, el estado del leproso, también en los otros dos mazos.

## Documentación

[Diseño](docs/GDD.md) · [Los tres mazos](docs/MAZOS.md) · [Mecánicas](docs/MECANICAS.md) · [Decisiones](docs/DECISIONS.md) · [Dirección de arte](docs/ART_DIRECTION.md) · [Estado del proyecto](docs/ESTADO.md)

## Licencia y créditos

El código es mío y **no tiene licencia abierta**: copiarlo, modificarlo, difundirlo o usarlo necesita una licencia de pago ([LICENSE](LICENSE)). Si te interesa, escríbeme a [dasikuhp@gmail.com](mailto:dasikuhp@gmail.com). Los recursos de terceros conservan las suyas:

- [Kenney](https://kenney.nl): CC0 1.0.
- [game-icons.net](https://game-icons.net): CC BY 3.0, con los autores en [assets/CREDITS.md](assets/CREDITS.md).
- Tipografías: SIL OFL 1.1.
- Las ilustraciones están generadas con IA; el detalle está en [assets/CREDITS.md](assets/CREDITS.md).

<div align="center">
  <sub>Hecho por <a href="https://github.com/DasikuHp">DasikuHp</a></sub>
</div>
