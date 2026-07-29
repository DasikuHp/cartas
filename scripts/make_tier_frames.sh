#!/usr/bin/env bash
# MARCOS POR PELDAÑO. El marco es lo primero que ves de una carta, así que es
# donde tiene que leerse el peldaño: una carta de tier 4 no puede llevar el mismo
# marco que la que te dieron al empezar.
#
# No se redibuja nada: se TIÑE el marco base de cada mazo. Cada peldaño tiene su
# metal, y del 3 en adelante entra además un velo iridiscente (el foil de verdad,
# el que no se puede fingir con un tinte plano) generado como gradiente de arcoíris
# y fundido en softlight sobre el marco.
#
#   1  el marco tal cual, sin tocar     — carta de partida
#   2  plata fría                       — primera fusión
#   3  oro                              + foil suave
#   4  violeta                          + foil medio
#   5  incandescente                    + foil fuerte
#
# Comprobar-primero: no rehace lo que ya existe.
# Uso: bash scripts/make_tier_frames.sh [--force]
set -euo pipefail
cd "$(dirname "$0")/.."
OUT=assets/cards/frames
mkdir -p "$OUT"

# tinte = colorchannelmixer (rr rg rb | gr gg gb | br bg bb), y un realce de
# contraste para que el metal no quede lavado.
tinte_2="colorchannelmixer=.86:.06:.06:0:.06:.90:.06:0:.10:.10:1.05:0,eq=contrast=1.10:saturation=0.55"
tinte_3="colorchannelmixer=1.18:.10:0:0:.06:.94:0:0:0:0:.55:0,eq=contrast=1.14:saturation=1.25"
tinte_4="colorchannelmixer=.92:.10:.30:0:.20:.60:.30:0:.35:.15:1.15:0,eq=contrast=1.16:saturation=1.30"
tinte_5="colorchannelmixer=1.30:.20:.10:0:.35:.80:.10:0:.20:.10:.80:0,eq=contrast=1.22:saturation=1.45:brightness=0.04"

# Cuánto pesa el velo iridiscente en cada peldaño (0 = nada).
foil_3=0.16
foil_4=0.26
foil_5=0.38

for mazo in leproso:frame burgues:frame_burgues mago:frame_mago; do
  nombre="${mazo%%:*}"; base="assets/cards/${mazo##*:}.png"
  [[ -f "$base" ]] || { echo "falta $base"; exit 1; }
  read -r W H < <(ffprobe -v error -show_entries stream=width,height -of csv=p=0 "$base" | tr ',' ' ')
  for t in 2 3 4 5; do
    dst="$OUT/frame_${nombre}_t${t}.png"
    if [[ -f "$dst" && "${1:-}" != "--force" ]]; then continue; fi
    tinte_var="tinte_$t"; tinte="${!tinte_var}"
    foil_var="foil_$t"; foil="${!foil_var:-0}"
    if [[ "$foil" == "0" ]]; then
      ffmpeg -y -loglevel error -i "$base" -vf "$tinte" -frames:v 1 "$dst"
    else
      # El velo: un arcoíris en diagonal, difuminado, fundido en softlight. Es lo
      # que hace que el metal parezca tener capa y no color.
      ffmpeg -y -loglevel error -i "$base" \
        -f lavfi -i "gradients=s=${W}x${H}:c0=0xff2d6f:c1=0x2dffd5:c2=0xffd52d:c3=0x6f2dff:x0=0:y0=0:x1=${W}:y1=${H}:nb_colors=4:d=1" \
        -filter_complex "[0:v]${tinte}[m];[1:v]boxblur=40:1,format=rgba,colorchannelmixer=aa=${foil}[f];[m][f]blend=all_mode=softlight:all_opacity=1,format=rgb24" \
        -frames:v 1 "$dst"
    fi
  done
done
echo "marcos por peldaño listos en $OUT"
ls "$OUT" | tr '\n' ' '; echo
