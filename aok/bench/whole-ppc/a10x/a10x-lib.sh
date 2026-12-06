S=/private/tmp/claude-501/-Users-mke-git-ish-AOK/7b3fb99e-2b30-444a-9291-e34744be360f/scratchpad; D=5c56dee8545a5a555e052ecd50aa0e3ca9334a3b; cd $S/os9
q() { # (a handshake through the nc relay now and then reads nothing: no command was sent, so try again)
 local i o; for i in 1 2 3 4; do o=$(python3 -I ~/git/aok-vm/aok/bench/macos9/qmp.py 127.0.0.1:4561 "$@" 2>&1) && { [ -n "$o" ] && echo "$o"; return 0; }
 echo "$o" | grep -q JSONDecodeError || { echo "$o" >&2; return 1; }; sleep 1; done; return 1; }
cmd() { q keydown meta_l sleep 0.3 key $1 sleep 0.3 keyup meta_l; }
cap() { xcrun devicectl device capture screenshot --device $D --destination $1 >/dev/null 2>&1; }
ocr() { $S/up/a10x/ocr $1; }
