# shellcheck shell=bash
# shellcheck disable=SC2154,SC2034,SC2016  # out lo asigna tap_run; MEM1 y MEM2 los lee quien lo incluye; el $ de un f-string es texto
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
# candado <proyecto> <sha>: escribe el memory.lock del proyecto.
candado() { mkdir -p "$1/.barrilete"; printf 'repo=o/memoria\nsha=%s\nproject=barrilete\n' "$2" >"$1/.barrilete/memory.lock"; }
# --- #469: límites del índice, copia con solo la carpeta del proyecto y copia anterior. $TMP es la carpeta del test.
# copia_vieja <dest> <repo> <sha>: la copia que dejaban los instaladores antes de #469: todo el repo, con su historia,
# sin `origin` y con el manifiesto en .git/barrilete-manifest.
copia_vieja() {
  tap_run out 0 git clone -q --no-checkout "$2" "$1"
  tap_run out 0 git -c advice.detachedHead=false -C "$1" checkout -q --detach "$3"
  tap_run out 0 git -C "$1" remote remove origin
  tap_run out 0 python3 - "$1" <<'PY'
import hashlib, os, sys
dest, paths = sys.argv[1], []
for base, dirs, files in os.walk(dest):
    if os.path.relpath(base, dest) == ".git":
        dirs[:] = [d for d in dirs if d == "refs"]
        files = [n for n in files if n in ("HEAD", "packed-refs")]
    paths += [os.path.join(base, n) for n in files if n != ".DS_Store"]
total = hashlib.sha256()
for p in sorted(paths):
    with open(p, "rb") as fh:
        total.update(os.fsencode(os.path.relpath(p, dest)) + b"\0" + hashlib.sha256(fh.read()).digest())
with open(os.path.join(dest, ".git", "barrilete-manifest"), "w") as fh:
    fh.write(total.hexdigest() + "\n")
PY
}
# ensucia_vieja <copia> <editado|nuevo|commit|rama>: trabajo local en una copia de antes de #469. deja en $HEAD469 su HEAD.
ensucia_vieja() {
  case $2 in
    editado) printf 'mío\n' >>"$1/barrilete/uno.md" ;;
    nuevo) printf 'mío\n' >"$1/barrilete/nota.md" ;;
    commit) tap_run out 0 git -C "$1" commit -q --allow-empty -m mio ;;
    rama) tap_run out 0 git -C "$1" branch mia ;;
  esac
  tap_run HEAD469 0 git -C "$1" rev-parse HEAD
}
# queda_vieja <copia> <toque>: 0 si la copia sigue siendo la de antes y conserva ese trabajo local.
queda_vieja() {
  [ -e "$1/.git/HEAD" ] && [ "$(cat "$1/.git/HEAD")" = "$HEAD469" ] || return 1
  case $2 in
    editado) grep -qx 'mío' "$1/barrilete/uno.md" ;;
    nuevo) [ -f "$1/barrilete/nota.md" ] ;;
    commit) [ -f "$1/barrilete/uno.md" ] ;;   # el commit es el HEAD que ya se comparó
    rama) [ -f "$1/.git/refs/heads/mia" ] ;;
    *) return 1 ;;
  esac
}
# cuantos_con <texto> <dir>: deja en $n cuántos archivos (y objetos de git, si hay un .git) de <dir> tienen <texto>. Si <dir>
# no existe o no tiene archivos deja `sin-copia`: un "0" de una copia que no se hizo no prueba nada.
cuantos_con() {
  cat >"$TMP/busca.py" <<'PY'
import os, subprocess, sys
text, root = os.fsencode(sys.argv[1]), sys.argv[2]
hits = 0
if not any(files for _, _, files in os.walk(root)):
    sys.exit(print("sin-copia"))
def stop(error):
    raise error
for base, dirs, files in os.walk(root, onerror=stop):
    for name in files + dirs:
        path = os.path.join(base, name)
        data = os.fsencode(os.path.relpath(path, root))
        if os.path.islink(path):
            data += os.fsencode(os.readlink(path))
        elif os.path.isfile(path):
            with open(path, "rb") as fh:
                data += fh.read()
        hits += text in data
    if ".git" in dirs:
        objects = subprocess.run(["git", "--git-dir", os.path.join(base, ".git"), "cat-file", "--batch-all-objects",
                                  "--batch"], capture_output=True, check=True).stdout
        hits += text in objects
print(hits)
PY
  tap_run n 0 python3 "$TMP/busca.py" "$1" "$2"
}
# hecho_de_linea <repo> <id> <n>: un hecho de barrilete/ cuya línea del índice tiene exactamente n caracteres (con tildes:
# son más bytes que caracteres).
hecho_de_linea() {
  tap_run out 0 python3 -c 'import sys
repo, fid, n = sys.argv[1], sys.argv[2], int(sys.argv[3])
text = "é" * (n - len(f"- `{fid}` (lesson): "))
open(f"{repo}/barrilete/{fid}.md", "w", encoding="utf-8").write(f"---\nid: {fid}\ntype: lesson\n---\n{text}\n")' "$1" "$2" "$3"
}
# rellenar <repo> <bytes>: agrega hechos a barrilete/ para que el índice crezca exactamente <bytes> bytes (de 60 en adelante),
# con líneas de menos de 300 caracteres.
rellenar() {
  tap_run out 0 python3 -c 'import sys
repo, need, i = sys.argv[1], int(sys.argv[2]), 0
while need:
    size = need if need <= 260 else (200 if need >= 320 else need - 100)
    fid = f"r{i:03d}"
    text = "x" * (size - len(f"- `{fid}` (lesson): ") - 1)
    open(f"{repo}/barrilete/{fid}.md", "w").write(f"---\nid: {fid}\ntype: lesson\n---\n{text}\n")
    need, i = need - size, i + 1' "$1" "$2"
}
# rama469 <repo> <nombre>: una rama desde MEM1 para cambiarle la memoria; sube469 <repo>: la commitea, deja su SHA en SHA469
# y vuelve a main.
rama469() { tap_run out 0 git -C "$1" checkout -q -B "$2" "$MEM1"; }
sube469() {
  tap_run out 0 git -C "$1" add -A
  tap_run out 0 git -C "$1" commit -qm limite
  tap_run SHA469 0 git -C "$1" rev-parse HEAD
  tap_run out 0 git -C "$1" checkout -q main
}
