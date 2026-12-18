# The BAT registers' mtspr and mfspr in the streams (emkey1/qemu f7d41aa9b2, 2026-12-18)

Mac OS X turns DBAT0 on and off around its copy window for every copy in or out of a user's memory. Each
`mtspr` of a BAT began a TB of TCG's: over a boot of Tiger on two CPUs and the workload suite on m6
(`QEMU_AOK_STATS=2`, `tcg-entries-before.txt`), 228,781 entries at 0xaca14 (`mtspr DBAT0U,r0`) and 228,779
at 0xac9ec (`mtspr DBAT0L,r11`): 457 thousand of 489 thousand.

Now `mtspr` of a BAT is a call to QEMU's helper with the number TCG's code passes, and `mfspr` a load of
its word, for a supervisor whose SPR callbacks are TCG's ones for that number (`bat.diff`).

| file | what |
|---|---|
| `bat.diff` | the change, as tested (on acb0d7b2c5) |
| `bat-gates.sh`, `bat-gates.log` | MBP5 ~/aok-hr: ctxtest on the engine before and on Homebrew's QEMU, then every PowerPC gate on the new engine (its "new" and control lines there read NO RESULTS: copied binaries without `-L`; redone in bat-ctl) |
| `bat-ctl.sh`, `bat-ctl.log` | ctxtest on the new engine and three deliberate faults, run from the build directory |
| `tcg-entries-before.txt`, `-after.txt` | the main loop's entries into TCG's code, and the top of the profile |
| `batab.txt` | the workload suite, `ws.sh batab 3 2 wc: clk:` (wc = new, clk = acb0d7b2c5) |

## Results

* TCG's code entered 489,295 times before, 34,475 after; streams 15.98 million and 15.45 million.
* ctxtest T11 (`../ctx/ctxgen.py`: DBAT2 and IBAT2 remapped, the four words read back) passes on
  Homebrew's QEMU 11.1, the engine before and the new one, with and without the gadgets and the TLB
  contexts. Faults: the helper's flush skipped (the old block's word and code stay), the other half read,
  the wrong BAT written: each fails it in its own check.
* The PowerPC gates (kit 166 lines, TLBFOLD, heapstress, vectest, fpstress, ctxtest) pass.
* Workload suite on m6, 2 CPUs, three interleaved rounds: 1.3% faster by geometric mean of medians
  (perl 4%, forkexec, bunzip2, python 3%; shloop 2.7% slower, inside its spread); every checksum the same.

MBP5's `~/aok-vm-bench/ctx` had the November ctxtest (T1-T8); it now has this one, with the old files kept
as `*.pre-1218`.
