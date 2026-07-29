#!/usr/bin/env bash
# rembg recortó al tendero pero SE COMIÓ EL CARTEL DE "TIENDA": está separado del
# cuerpo y el segmentador no lo cuenta como parte de la figura.
#
# Arreglo: el alfa final es el MÁXIMO entre lo que dijo rembg y la luminancia del
# original umbralizada. El fondo es negro puro, así que sigue fuera; el cartel es
# claro, así que vuelve. Ni se pierde el recorte fino de la figura ni se pierde
# lo que cuelga de ella.
set -euo pipefail
cd "$(dirname "$0")/.."
DIR=assets/cards/art
RAW=$DIR/_raw_tendero
for raw in "$RAW"/tendero-*.png; do
  b="$(basename "$raw")"
  cur="$DIR/$b"
  [[ -f "$cur" ]] || continue
  tmp="$DIR/.fix_$b"
  ffmpeg -y -loglevel error -i "$cur" -i "$raw" -filter_complex \
    "[0:v]alphaextract[a];\
     [1:v]format=gray,curves=all='0/0 0.10/0 0.24/1 1/1'[l];\
     [a][l]blend=all_mode=lighten,format=gray[m];\
     [1:v][m]alphamerge,format=rgba" -frames:v 1 "$tmp"
  mv -f "$tmp" "$cur"
done
echo "cartel recuperado en $(ls "$RAW"/tendero-*.png | wc -l) frames"
