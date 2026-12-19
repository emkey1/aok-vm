# How an idle Mac OS X 10.5 waits on the engine (2026-12-19, m6)

The question: does Leopard's idle loop let the host sleep, or does the engine
emulate a spin? Leopard 10.5 on the macOS build of the engine (ab5f9df6b9 plus
6e71095afa's USB clock id), `-machine mac99,via=pmu`, two 7400 CPUs, 2 GB, the
board's USB keyboard and mouse (`leo-hubless.sh LABEL`, disk with snapshot=on).

**It sleeps.** XNU's idle loop on the 7400 sets HID0's DOZE bit, then loops
`sync; mtmsr POW|EE; isync; b` (at 0xb5f4c, read with `leo-xp.py LABEL "xp/40wx 0xb5ec0"`).
QEMU's 7400 counts DOZE as power saving (check_pow_hid0: DOZE, NAP or SLEEP),
so the mtmsr halts the vCPU until an interrupt. Sampled registers (`leo-pow.py`):
nearly every sample of an idle guest is at 0xb5f54 with MSR 0x49000 (POW, EE,
ME) and HID0 0x8084c000. (HMP's `info cpus` shows no vCPU halted even then: it
kicks the vCPU to answer.)

Host CPU of the QEMU process each minute after its start (`leo-cpuline.sh PID 16`):

| minute | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9-13 | 14-16 |
|---|---|---|---|---|---|---|---|---|---|---|
| host CPU | 71% | 131% | 182% | 187% | 188% | 172% | 173% | 83% | 2% | 1% |

Minutes 2-8 are Leopard's own work after boot (user processes: the samples sit in
the commpage and in applications, one vCPU busy while the other dozes, so the
round-robin TCG thread never sleeps). From minute 9 an idle desktop costs
1-2% of a host core with the display on, and 3% while Leopard dozes the display.
Nothing to change in the engine.
