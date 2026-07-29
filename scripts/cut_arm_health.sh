#!/usr/bin/env bash
# Parte cada brazo de energía en 8 bandas horizontales para el medidor de VIDA
# (src/ui/arm_health.gd). Trozo 0 = puño (arriba), 7 = muñeca (abajo).
#
# El pad a múltiplo de 8 es obligatorio: los originales miden 1001, 977 y 954 de
# alto y ninguno divide entre 8, así que sin él la última banda se comía píxeles.
# Se rellena con negro TRANSPARENTE, no con negro: apiladas, las ocho bandas
# reconstruyen el brazo exacto sin costura visible.
#
# Comprobar-primero: si las bandas ya existen no se rehace nada.
# Uso: bash scripts/cut_arm_health.sh [--force]
set -euo pipefail

cd "$(dirname "$0")/.."
SRC=assets/ui/energia
OUT=assets/ui/vida
N=8

mkdir -p "$OUT"
for c in leproso burgues mago; do
  for k in $(seq 0 $((N - 1))); do
    dst="$OUT/brazo_${c}_${k}.png"
    if [[ -f "$dst" && "${1:-}" != "--force" ]]; then continue; fi
    ffmpeg -y -loglevel error -i "$SRC/brazo_$c.png" \
      -vf "format=rgba,pad=iw:ceil(ih/$N)*$N:0:0:color=black@0.0,crop=iw:ih/$N:0:$k*ih/$N" \
      -frames:v 1 "$dst"
  done
done
echo "bandas de vida listas en $OUT"
