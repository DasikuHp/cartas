# DECISIONS — registro de decisiones de diseño (debate EGO)

Sustituye a `ego-memory` (no disponible en el contenedor). Cada entrada: decisión, quién ganó el
debate diablo/ángel/juez y por qué. Fecha: 2026-07-26.

## D1 — Motor: Godot 4.3, 2D, lógica pura headless (ángel, confianza alta)
Godot es la única ruta respaldada por infraestructura real (binario 4.3 mono en el PC del
usuario, skill godot-rpg, repos de referencia MIT en Godot). 2D con criatura de partes modulares
(Kenney Monster Builder CC0). TODA la lógica de reglas en `RefCounted` puro sin nodos →
ejecutable con `--headless -s`, misma versión (4.3.stable.77dcf97d8) en contenedor y PC.
Compatibilidad 4.3 estricta: sin `Dictionary[K,V]` tipados (4.4+), sin `@abstract` (4.5+).
3D/Meshy: pipeline futuro de retratos, no bloquea nada.

## D2 — Datos: JSON con loader, NO .tres (juez, tras objeción (k) del diablo)
Diffs limpios en git, editable sin abrir Godot, y lo parsean por igual la lógica headless
(`JSON.parse_string`), el editor (fase 2) y el validador Node del contenedor. Los `.tres` con
sub-resources anidados generan ids regenerados y diffs ruidosos. Patrón Slay-The-Robot (MIT).

## D3 — Plantilla vs instancia (objeción capital (b) del diablo, aceptada)
Los `Resource`/plantillas de Godot se comparten por referencia: mutar un efecto mutaría TODAS
las copias. Por diseño: `CardTemplate`/`PartTemplate`/`EnemyTemplate` son inmutables;
`CardInstance`/`PartInstance` llevan TODO el estado mutable (uid, upgrade, nivel, contadores,
`fusion_lineage`) y son serializables a JSON (save).

## D4 — Cola de acciones FIFO con reglas R1–R6 escritas antes del código (objeción (c))
La re-entrada (Espinas encola contraataque mientras se itera; objetivo muere a mitad de
resolución) se resuelve por contrato, no por suerte: R1–R6 en el GDD §5, un test por regla
(T1–T6). Versión mínima ~90 líneas, sin prioridades ni interrupciones especulativas (YAGNI).

## D5 — RNG en 3 streams separados (objeción (d))
`combat` / `rewards` / `presentation`, semillados e independientes, estado serializable. Un
callback de presentación no puede desincronizar un replay. Sin esto, "RNG con semilla" es
mentira en cuanto hay UI.

## D6 — Evolución: 6 mecánicas especificadas, 2 implementadas (diablo: degradar y secuenciar)
El usuario pidió complejidad Y calidad. Seis sistemas a medias el día 1 es la cutrez prohibida;
dos excelentes + cuatro especificados con reglas de borde no lo es. Slice 1: partes apilables
con umbrales + harvest. Fase 2: fusión capada + Simbionte(X). Fase 3: metamorfosis + legendaria.

## D7 — Topes anti-degeneración (objeciones (e) y (f), demostradas con aritmética)
- Fusión: familias ABIERTAS y re-fusión permitida (la escalera sube fundiendo lo ya fundido), recurso raro, herencia MAX de
  contadores. Sin el cap, comprimir el mazo en 3 cartas de coste 1 con 8 efectos es LA
  estrategia dominante y mata la fase de mixeo.
- Legendaria: duplica UNA vez, solo contadores aditivos de combate, con cap explícito. Un
  duplicador persistente entre combates es 2^n automático: rompe sin descubrimiento.
- Spec-tests T23/T24 codifican ambos contratos desde el slice 1.

## D8 — Simbionte(X): zona de evaluación declarada por carta (objeción (g))
Solo `played_this_combat` o `in_hand`. No existe "en juego": no hay permanentes (evita construir
un sistema entero para una mecánica). La fusión no puede consumir un huésped referenciado.

## D9 — Verificación: Godot headless en el contenedor (decisión del usuario)
El usuario autorizó descargar Godot 4.3 Linux (~50 MB): la suite corre DE VERDAD aquí antes de
cada commit. Se cae así la objeción (a) del diablo (bucle dev roto). En el PC queda el editor,
el playtest y la fase 2. El README distingue "verificado headless" de "pendiente de playtest".

## D10 — Arte: CC0 + IA barata, texto SIEMPRE en UI (decisión del usuario)
Packs Kenney CC0 + ~15 iconos game-icons (CC-BY) + fuentes OFL descargados al repo. Imágenes IA
con el modelo más barato disponible, presupuesto ~8–10 generaciones, sin texto incrustado (el
texto lo renderiza la UI con Cinzel/Alegreya). Blender/Meshy: pendientes con specs en
`assets/PENDING.md`. Si el coste no es claramente bajo → parar y dejar pendiente.

## D11 — Sin gdUnit4, sin CI, sin C# (ego-restraint)
Runner de tests propio (~80 líneas, `extends SceneTree`). CI de GitHub sería un check mentiroso
(nada lo ejecuta con Godot hoy). GDScript único lenguaje pese al build mono del PC.
