S=/private/tmp/claude-501/-Users-mke-git-ish-AOK/7b3fb99e-2b30-444a-9291-e34744be360f/scratchpad; D=00008132-000948C93483001C; cd $S/os9
q() { python3 -I ~/git/aok-vm/aok/bench/macos9/qmp.py 100.80.152.33:4560 "$@"; }
cmd() { q keydown meta_l sleep 0.3 key $1 sleep 0.3 keyup meta_l; }
cap() { xcrun devicectl device capture screenshot --device $D --destination $1 >/dev/null 2>&1; }
ocr() { $S/up/a10x/ocr $1; }
