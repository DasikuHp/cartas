#!/usr/bin/env bash
# EL FONDO NEGRO SE VA, EL RESPLANDOR SE QUEDA.
#
# El arte del mago llegó sin alfa (rgb24): un rectángulo negro que, metido en la
# ventana del marco, se recorta contra él y se ve el canto. Con el foil encima se
# nota el doble.
#
# NO se usa rembg aquí a propósito. rembg segmenta por CONTENIDO y devuelve un
# recorte duro: a una llama o a un glifo le arrancaría el halo, que es justo lo
# que hace que el hechizo parezca luz. Como el fondo es negro PURO, la alfa
# correcta es la propia LUMINANCIA — el resplandor sale semitransparente y se
# funde con la ventana, que es lo que queremos.
#
# El original se guarda en `_raw/` antes de tocar nada. Comprobar-primero: no
# reprocesa lo que ya tenga alfa.
# Uso: bash scripts/glow_to_alpha.sh <carpeta> [--force]
set -euo pipefail
cd "$(dirname "$0")/.."
DIR="${1:-assets/cards/art/mago}"
RAW="$DIR/_raw"
mkdir -p "$RAW"

hechas=0; saltadas=0
for f in "$DIR"/*.png; do
  [[ -e "$f" ]] || continue
  base="$(basename "$f")"
  # Tener canal alfa no basta: `card_piromancia` llegó en rgba con la alfa a 255
  # ENTERA, o sea opaca, y por mirar solo el formato se saltaba y seguía
  # enseñando su recuadro negro. Lo que decide es el MÍNIMO del canal alfa: si no
  # hay ni un píxel transparente, ese PNG no está recortado.
  amin="$(ffmpeg -v error -i "$f" -vf "alphaextract,signalstats,metadata=print:key=lavfi.signalstats.YMIN"     -f null - 2>&1 | grep -o "YMIN=[0-9]*" | head -1 | cut -d= -f2 || true)"
  if [[ -n "$amin" && "$amin" -le 8 && "${2:-}" != "--force" ]]; then saltadas=$((saltadas+1)); continue; fi
  # El original SIEMPRE se guarda antes de sobrescribir. Si ya hay copia, se
  # respeta la primera: es el único negativo que queda.
  [[ -f "$RAW/$base" ]] || cp "$f" "$RAW/$base"
  tmp="$DIR/.tmp_$base"
  # La curva mata el negro residual del fondo (todo lo que baja de 0.08 se va a
  # cero) sin aplanar el degradado del halo.
  ffmpeg -y -loglevel error -i "$RAW/$base" -filter_complex \
    "[0:v]format=gray,curves=all='0/0 0.08/0 0.30/0.55 1/1'[a];[0:v][a]alphamerge,format=rgba" \
    -frames:v 1 "$tmp"
  mv -f "$tmp" "$f"
  hechas=$((hechas+1))
done
echo "alfa por resplandor: $hechas procesadas, $saltadas ya tenían alfa · originales en $RAW"
