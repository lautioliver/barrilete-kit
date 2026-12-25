# shellcheck shell=bash
# shellcheck disable=SC2154,SC2034  # out lo asigna tap_run; MEM1 y MEM2 los lee quien lo incluye
# Se incluye (no se corre) desde los tests de #443: un barrilete-memory falso y local, sin red.
# crear_memoria <dir>: deja el repo en <dir> con dos commits y sus SHA en MEM1 y MEM2. barrilete/tres.md solo está en MEM2.
# Necesita tap.sh y la identidad de git por variables de entorno.
hecho() { # hecho <dir> <carpeta> <id> <type> <primera línea> [segunda línea]
  mkdir -p "$1/$2"
  printf -- '---\nid: %s\ntype: %s\ndate: 2026-12-01\nsource: https://github.com/o/r/pull/1\n---\n%s\n' "$3" "$4" "$5" >"$1/$2/$3.md"
  [ -z "${6:-}" ] || printf '%s\n' "$6" >>"$1/$2/$3.md"
}
crear_memoria() {
  git init -q -b main "$1"
  hecho "$1" barrilete uno decision "Primera línea de uno." "Segunda línea de uno."
  hecho "$1" barrilete dos lesson "Primera línea de dos."
  : >"$1/barrilete/.gitkeep"
  hecho "$1" poncho ajeno convention "Hecho de otro proyecto."
  tap_run out 0 git -C "$1" add -A
  tap_run out 0 git -C "$1" commit -qm v1
  tap_run MEM1 0 git -C "$1" rev-parse HEAD
  hecho "$1" barrilete tres convention "Primera línea de tres."
  tap_run out 0 git -C "$1" add -A
  tap_run out 0 git -C "$1" commit -qm v2
  tap_run MEM2 0 git -C "$1" rev-parse HEAD
}
# head_de <checkout>: el contenido de .git/HEAD (un SHA si está suelto), o nada si no hay checkout.
head_de() { if [ -f "$1/.git/HEAD" ]; then cat "$1/.git/HEAD"; fi; }
# candado <proyecto> <sha>: escribe el memory.lock del proyecto.
candado() { mkdir -p "$1/.barrilete"; printf 'repo=o/memoria\nsha=%s\nproject=barrilete\n' "$2" >"$1/.barrilete/memory.lock"; }
