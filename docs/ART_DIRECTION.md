# ART DIRECTION — SYMBIONT

Objetivo: que assets de tres orígenes (Kenney CC0, iconos game-icons, arte IA) lean como UN solo
juego con estándar visual "nivel Slay the Spire", sin ilustrador. La coherencia se compra con
paleta, outline y tipografía — no con más assets.

## Paleta (bioma húmedo/orgánico)

- Fondo profundo: `#1a1423` (violeta casi negro) · Superficie UI: `#2b2233`
- Carne/criatura: `#7a4b8f` (violeta), `#4b8f7a` (verde bilis), `#8f7a4b` (quitina ámbar)
- Acentos de estado: daño `#e2504c`, block `#4c9be2`, veneno `#7ee24c`, energía `#e2c84c`
- Rarezas: común `#b8b8c0` · rara `#4c9be2` · legendaria `#e2c84c`
- Regla: TODO sprite ajeno (Kenney, IA) se integra con un tinte de la paleta (modulate en Godot)
  y un outline oscuro `#120d18` de 2-3 px. El outline unifica flat-Kenney con render-IA.

## Composición de la criatura (el "momento estrella")

Chasis central (torso) con **6 slots de anclaje**: cabeza, fauces, dorso, flanco izq, flanco
der, cola. Cada `PartTemplate.sprite` se monta en su slot con offset y z-index fijos declarados
por slot (no por parte). Partes Kenney Monster Builder como base; al subir de nivel un rasgo, la
parte escala (nivel 1→3→5 = 1.0→1.15→1.3) y gana un tinte de acento. Verificación de anclajes:
pendiente del primer arranque en editor (PC) — está PENDIENTE, no hecha.

## Cartas

Marco: Kenney Boardgame Pack + UI Pack (paneles 9-slice). Icono central: game-icons SVG tintado
por familia. **El texto SIEMPRE lo renderiza la UI** (nunca incrustado en imágenes):
- Título: **Cinzel** (semibold, tracking amplio).
- Cuerpo/reglas: **Alegreya** (aguanta 12-14 px; con outline sutil o panel, nunca sobre arte).
- Números grandes (coste, daño): Cinzel bold escalado por magnitud (ver GDD §7).

## Arte IA (contenedor, modelo económico)

Piezas: 3 fondos de bioma 16:9 (ciénaga, cueva quitinosa, nido), retrato del jefe Colmena Alfa,
chasis de criatura (pose idle, fondo neutro para recorte), 2–4 retratos de enemigos clave.
Prompt base común (coherencia): "dark organic creature concept art, bioluminescent purple and
bile-green palette, painterly, no text, no watermark, single subject centered". Sin texto en la
imagen JAMÁS. Cada pieza registra prompt + modelo en `assets/CREDITS.md`.

## Pipeline futuro (PC — Blender / Meshy)

Para sustituir progresivamente los composites: modelar criatura/partes en 3D → render a sprite
2D (cámara fija 3/4, luz dura violeta + rim verde) → mismo outline y paleta. Specs concretas por
pieza en `assets/PENDING.md`. Meshy: generar malla desde los concepts IA ya aprobados.
