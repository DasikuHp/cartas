# Referencias de juice — constantes medidas

Los números de `src/ui/fx/tween_kit.gd` no son inventados. Salen de ver dos
referencias y extraer los valores concretos que usan, no adjetivos.

## Fuentes

1. **Balatro's Card Dragging & Game Feel in Godot 4.4** —
   <https://www.youtube.com/watch?v=x5RVUs6Qhls>
   Mismo motor y mismo problema: arrastre de cartas con inercia.
2. **Slay the Spire Clone Godot 4: Card Aiming (03/08)** — GodotGameLab,
   <https://www.youtube.com/watch?v=Mt6JaE1xn6w>
   El arco de apuntado y el flujo de targeting.

Descartados por mala relación valor/coste: *Recreating Balatro's Game Feel*
(Mix and Jam, es un port a Unity) y *Juice it or lose it* (Jonasson & Purho,
2012 — canónico pero general, no aporta números que no tuviéramos).

## Constantes extraídas

| Parámetro | Valor | Dónde vive |
|---|---|---|
| Escala en reposo / hover / arrastre | 1.0 / 1.10 / 1.30 | `CARD_SCALE_*` |
| Duración del tween de escala | 0.125 s | `CARD_SCALE_TIME` |
| Seguimiento del ratón | `lerp` a velocidad 22 × delta | `CARD_FOLLOW_SPEED` |
| Interpolación de la rotación | velocidad 12 | `CARD_ROT_SPEED` |
| Factor de rotación por velocidad | 0.85 | `CARD_ROT_FACTOR` |
| Desplazamiento de la sombra | 12 px izquierda + abajo, rotada con la carta | `SHADOW_OFFSET` |
| Alfa de la sombra | 100/255 ≈ 0.39 | `SHADOW_ALPHA` |
| z-index al arrastrar | 100 → 0 al soltar | `Z_CARD_*` |
| Puntos del arco de apuntado | 8 | `ARC_POINTS` |
| Curva del arco | `1 − (1 − t)³` aplicada al eje vertical | `arc_ease()` |

## Detalles de implementación que sólo se ven mirando

- **El arrastre no usa `Tween`.** Usa interpolación por `delta`, de forma que es
  independiente del frame rate y la carta llega siempre en el mismo tiempo real.
  Mezclar tweens con seguimiento de ratón produce tirones.
- **La inclinación sale de la VELOCIDAD**, no del índice en la mano: la carta
  ondea como tela al moverla rápido y se endereza sola al parar.
- **El tween de escala lleva guard.** Si ya se va hacia esa escala, no se
  reinicia; y si hay otro vivo, se mata primero. Sin esto el hover parpadea al
  entrar y salir rápido.
- **Flujo de apuntado (Slay the Spire).** Al arrastrar una carta con objetivo
  por encima de la zona de juego, la carta **se ancla en el centro, encima de
  todas las demás**, y el arco toma el relevo. Clic derecho cancela; bajar el
  ratón por debajo de la línea también.
- **El arco va en la capa superior.** Si no, lo tapan las cartas de la mano.
- **`width_curve` fina en el origen y gruesa en la punta** — un `Line2D` de
  grosor uniforme se lee como un cable, no como una flecha.
