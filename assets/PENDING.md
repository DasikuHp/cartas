# PENDING — assets por crear en el PC (Blender / Meshy)

Specs comunes: paleta y outline de `docs/ART_DIRECTION.md` (violeta `#7a4b8f`, verde bilis
`#4b8f7a`, quitina `#8f7a4b`, outline `#120d18` 2-3 px), PNG con alpha, sin texto incrustado.
Pipeline 3D→2D: modelar en Blender (o generar malla en Meshy desde el concept IA), render
cámara fija 3/4, luz dura violeta + rim verde, exportar sprite.

| Pieza | Specs | Uso |
|---|---|---|
| Chasis de criatura del jugador, pose idle + pose golpeado | 512×512, alpha, **6 anclajes documentados** (cabeza, fauces, dorso, flanco izq, flanco der, cola) con coordenadas en px | El "momento estrella": las partes se montan sobre él |
| 10 sprites de parte (uno por PartTemplate de `data/parts.json`) | 256×256, alpha, diseñados para superponerse al chasis en su slot | Sustituyen a los composites Kenney |
| Retrato jefe Colmena Alfa | 1024×1024, alpha | Pantalla de combate del jefe |
| 7 retratos de enemigos normales/élite | 512×512, alpha | Si los concepts IA de `ai/` no dan la talla |
| 3 fondos de bioma (ciénaga, cueva quitinosa, nido) | 1920×1080 | Fondos de combate (versión IA provisional en `ai/`) |
| Marco de carta propio (común/rara/legendaria) | 512×716, 9-slice friendly | Sustituye al marco Kenney cuando haya identidad propia |
| 4 glifos del bestiario: robo de carta, candado/sello, ritual, ordalía | SVG monocromo estilo game-icons, 512×512 | Hoy se PRESTAN glifos que ya estaban (carta robada→`card-draw`, sello→`turtle-shell`/`fangs`, ritual→`hive`, ordalía→`hourglass`) y sólo se distinguen por tinte. Ver `SymTheme.INTENT_ICON` y `POWER_ICON` |

Verificación pendiente en el PC (NO hecha aquí): anclajes reales de las partes Kenney sobre
el chasis en el editor de Godot (offsets por slot, z-index) — ver ART_DIRECTION.md.
