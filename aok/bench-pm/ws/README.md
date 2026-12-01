# The workload suite under Tiger (2026-12-01)

Xbench is one view; this is another: 17 programs Tiger already has (and pkgsrc's openssl and bzip2), run in
the guest over ssh and timed there with Time::HiRes, each printing `NAME SECONDS`, and checksums of what they
produced (`sum ...`) so a wrong answer shows. Repeats to about 0.5% on an idle M6.

| file | what |
|---|---|
| `ws-guest.sh` | in the guest: fork+exec x1000, a shell loop, perl/python/ruby/php hashes, sqlite 40,000 inserts, openssl sha1 and aes, md5, gzip/gunzip, bzip2/bunzip2 of 16 MB, find, ls -lR, tar |
| `ws.sh TAG ROUNDS SMP ENGINE:ENV ...` | on the host: boots Tiger on each engine in turn (`osx-run.sh ... app` plus slirp ssh on 2224), 60 s settle, runs the suite; results in `logs-ws/TAG.txt` |
| `wssum.py RESULTS` | per test the runs and median of each variant, the ratio to the first, the geometric mean, and whether every checksum agrees |
| `tbpairs.py TBCOUNT NM` | from `QEMU_AOK_TBCOUNT`'s file: gadgets and adjacent pairs by dynamic count, the fused ones marked |
| `ws-build.sh`, `m6-wc-build.sh` | PowerPC builds with slirp (MBP5; m6, where Homebrew has libslirp) |

Disks: MBP5 `macosx/work/tiger-final5.qcow2`; m6 `WS_IMG=.../work/tiger.qcow2` (the A9's disk). The guest's sshd
takes the Air's keys only: on m6 the suite runs under `ssh -A m6` from the Air (the agent forwarded, no key
copied). Never build on the host while it times (a build during one run made `find` take 981 s).

## Fused pairs with loads and stores (engine f0fa80a678)

`QEMU_AOK_TBCOUNT` over the suite: 58 billion gadgets, 5.2 per TB entered. The pairs most executed and not fused:
two loads 4.6%, two stores 3.9%, load+addi 1.9%, two moves 1.3%, then a long tail. `mp1.txt`: lwz+lwz and stw+stw
(`QEMU_AOK_NO_MEM_PAIRS=1` the old way, a measuring switch not committed), geometric mean 0.9%. `gp1.txt`: 48 more
from `genpairs.py` (`QEMU_AOK_NO_GEN_PAIRS=1`): 6.9% more, every test faster.

| median s, 3 runs | 48 pairs | without | ratio |
|---|---|---|---|
| forkexec | 7.07 | 7.63 | 1.079 |
| shloop | 5.42 | 5.97 | 1.101 |
| python | 2.68 | 2.90 | 1.082 |
| sqlite | 5.92 | 6.76 | 1.142 |
| bzip2 | 5.61 | 6.08 | 1.084 |
| find | 4.50 | 5.01 | 1.113 |

Checksums the same in every run. Gates on MBP5 for both: ctxtest (a first FAIL read all zeros, the harness's
fixed 4 s wait on a binary's first, cold launch; three runs after: PASS), the kit 166 lines identical,
heapstress, tlbfold 0 of 120000, vectors 42/42, AltiVec 720/720.

## Two CPUs (engine f0fa80a678 against fe93764877, MBP5)

`smp2.txt`, three rounds at `-smp 2`, MBP5 (noisier than m6: spreads of 5-8%): geometric mean 3.0% faster,
fork+exec 14%, the shell loop 15%, sqlite 8%; a few tests within the noise either way. Checksums agree.

## BAT writes (engine 24f1b368fe)

`ws-prof.sh` (a host sample over the suite) after the pairs: 9.4% of the vCPU in `tlb_flush_page_locked` and
`tlb_flush_page_by_mmuidx_async_0`, all from `helper_store_dbatu`. A counting build: 913,561 DBATU writes over a
boot and one suite, all DBAT0/1, every one off-to-on or on-to-off of a 128 KB window, 64 pages flushed each.
The fix flushes the one range that mattered, as one run. `bat1.txt` (`QEMU_AOK_BAT_OLD=1` the old way, a
measuring switch): 8.4% faster, md5 1.418, sha1 1.375, aes 1.185, gunzip 1.102. `bat2.txt`: the committed
form, two rounds, the same times. Mac OS 9 hung at 0x00f268d0 with the skip applied to a write that leaves
a BAT off (found by switching each half off in turn); such writes flush both ranges as before.

`tbleft.py TBCOUNT NM-OLD NM-NEW`: replays fusion with the current pairs over a count file: dispatches are
now 69% of gadgets, and what is left unfused is a thin tail (load+cmpi 0.8%, the rest under 0.5%, many of
them a compare that a compare+branch pair already takes).

## A data BAT leaves the jump cache alone (engine 00ac8433d2)

After 24f1b368fe the sample's next item was `tlb_flush_run_locked.cold.1`, 2.3%: the 33 jump-cache pages each
DBAT switch cleared. Code is never fetched through a DBAT, so those runs now clear none. `djc.txt`
(`QEMU_AOK_JC_DBAT=1` the old way): 6.9% faster, md5 1.459, sha1 1.359, tar 1.172, aes 1.167. Since the
pairs (f0fa80a678), the BAT changes together: md5 1.09 -> 0.37 s, sha1 1.67 -> 0.64 s, the suite about 15%.

## Triples: tried, dropped

`tbleft.py` left about 3.3% of gadgets as an op or a load just before a compare that a compare+branch pair had
already taken (load+cmpi 0.8%, addi+cmpl 0.5% ...). `triple-dropped.diff`: aok_gen_pair fusing a step with the
pair after it, and 48 triples from `gentriples.py`. They fired (a short boot: 3.03 million fusions against 2.99),
and ctxtest passed, and MBP5's four-front-end gates (`flush-gates.sh`, x86, RISC-V, arm64, PowerPC) passed on it;
but `tri.txt`, three interleaved rounds, geometric mean 0.994 (`QEMU_AOK_NO_TRIPLES=1` against): nothing. Not
committed.

## Two CPUs: where the time goes (engine 00ac8433d2)

On two CPUs the single-threaded tests run 10-15% slower than on one. A sample (`SMP=2 ws-prof.sh`): each vCPU's
busy time is 83% gadgets, as on one CPU; the waits are halts (qemu_process_cpu_events), exclusive sections 35 of
42,000. Counted (`QEMU_AOK_TBCOUNT`, `tbdiff.py`): Tiger runs 12% more gadgets on two CPUs (65.3 against 58.1
billion): kernel code run once per CPU at boot (counts exactly doubled), a lock spin around 0x33f80 (1.3%), and
user code in shared libraries (background daemons on the second CPU). The guest's own, not the emulator's.

## rfi and mtmsr without the BQL (engine c782d30242)

Every rfi and IR/DR-changing mtmsr took the BQL to raise CPU_INTERRUPT_EXITTB, though both end their TB without
chaining anyway. On MBP5 (`QEMU_AOK_EXITTB_OLD=1` the old way): `etb.txt` one CPU 0.5%, `etb2.txt` two CPUs 2.1%
(fork+exec 5%). Gates and Mac OS 9 pass.

## Xbench, the morning's engine against the day's (m6, one CPU, `m6-xb2.sh`)

| | 00ac8433d2 | b0b45c889e |
|---|---|---|
| CPU | 68.99, 62.48 | 67.43, 67.36 |
| Thread | 83.19, 82.71 | 77.23, 76.31 |
| Memory | 191.03, 178.64 | 143.84, 132.24 |
| Quartz | 58.74, 57.16 | 45.82, 45.74 |
| User Interface | 29.48, 29.15 | 19.95, 20.01 |

The CPU score moves with AltiVec Basic alone (626 against 990-1024 in one run). Memory +34%, Quartz +27%, UI +47%.

## A second round of pairs: tried, dropped

Counted over Xbench's Quartz and UI tests (`QEMU_AOK_TBCOUNT`, `tbleft.py`), what the first round left unfused is
led by rlwimi (rlwimi+add 1.8%, rlwinm+rlwimi 1.6%, about 9% in all) and mullw (2.5%). `pairs2-dropped.diff`: 29
more pairs from `genpairs.py` (PAIRS2), the first round's 48 unchanged. Gates and Mac OS 9 pass. But `p2.txt`, the
suite, 0.988 (1.2% slower with them), and `m6-p2.sh`, Xbench three rounds each: Quartz 56.85, 57.01, 59.36 against
55.14, 57.44, 57.30; UI 27.78, 31.04, 31.63 against 27.11, 29.10, 35.19 (noise). More fused gadgets is no longer
a gain by itself: like the triples, not committed.

## rfi and mtmsr without the main loop (engine 8th of the day, see git log)

QEMU_AOK_STATS over a 90-second boot: the main loop entered 12.1 million times, most of them rfi and mtmsr
leaving on purpose; their gadgets now look the next TB up themselves (4.1 million). `rl.txt` one CPU (m6) 0.5%,
`rl2.txt` two CPUs (MBP5) 0.6% (`QEMU_AOK_RFI_MAINLOOP=1` the old way). The round trip is cheap on these hosts;
committed for the fewer trips, gates passing.

## On the M4 iPad (app build 14 with engine c782d30242, 2026-12-01)

The iPad's own Tiger VM ("Mac OS X Tiger", two CPUs, sungem on en1, DHCP, pkgsrc sshd), reached over Tailscale at
100.80.152.33:2222 (the cable's 169.254 address and fd..:: tunnel reach the iPad too, but only while the guest has
its address: en1 needs DHCP set in Network preferences, or `sudo ipconfig set en1 DHCP` after each boot).
`ipad-m4-c782.txt`, one run: checksums identical to every Mac run; times against MBP5's two-CPU runs of
efe4b064da: fork+exec 8.99 against 7.23 s, shell loop 7.60 against 5.86, sqlite 7.94 against 6.38, md5 0.57
against 0.42, bzip2 6.16 against 5.32, find 5.80 against 4.05: the iPad at 70-85% of MBP5.

`ipad-ws.sh TAG [ROUNDS]` runs it all from the Air with no tap: start-vm.sh boots the VM, the suite runs over
Tailscale. `ipad-m4-efe4.txt` (app with efe4b064da, one run): checksums identical; times within a run of
c782d30242's (fork+exec 9.05 against 8.99, md5 0.60 against 0.57), as the Macs had it (0.5%).

## TLB table floor (see the engine's git log: "a TLB context CPU's tables in use keep at least 4096 entries")

`QEMU_AOK_TLB_MIN_BITS` (a measuring switch, every table): `tm2.txt` 10 bits 1.1%, `tm3.txt` 9 bits 0.9% and
12 bits 2.5%. The committed form, a 4096-entry floor for tables in use on TLB-context CPUs: `tf.txt` 4.0%
(`QEMU_AOK_TLB_FLOOR_OLD=1` against). `ws-rss.sh`: phys_footprint after the suite 442 MB against 446.

The M4 iPad's cable link (169.254.250.97:2222) connects but carries nothing: AOK VM's Local Network permission
is off (an outgoing connection from the guest to the Air's 169.254 address fails at once, "Host is down"), and
iOS gives a listening app's accepted local connections no data without it. Tailscale is a VPN, not local.

`ipad-ws.sh de79 2` (app with de7924214c, two rounds in one boot): the first round ran slow in the interpreters
(perl 3.61, ruby 8.67: just after boot, Tiger's indexing); the second against efe4b064da's one run: shell loop
7.30 against 7.87, sqlite 7.56 against 8.13, php 5.40 against 5.88, python 3.93 against 4.18 (the floor's 6-8%
on the iPad too); lsR and tar in a second round have a warm cache, not comparable. Checksums identical.

## Where the engine stands (2026-12-01, engine de7924214c)

The suite's sample (`ws-prof.sh`): 87.9% of the vCPU in gadgets; outside them only aok_ppc_lookup_pc (2.9%) is
over 1% (tlb_flush_page_locked 0.7%, BQL waits 0.6%, mmu_lookup1 0.5% after the TLB floor). An 8192-entry floor
against 4096: 1.003 (`QEMU_AOK_TLB_FLOOR_BITS`, measuring only), nothing.

The lookups that reach C (`aok_lookup_tb_ptr`, about 1.8% of the vCPU in all): 48.6 million over a boot and one
suite; at 40 million, the jump cache's two ways for the pc were both empty 15.7 million times (early, while it
fills), one empty 2.8 million, both full 21.5 million, of which 7.7 million held the pc under other flags: bits
13 and 25, MSR[FP] and MSR[VR] (Tiger turns FP and AltiVec on per process, lazily, so one library routine has a
TB for each). A larger cache costs a larger memset at every context switch that finds nothing (65,621 here);
hashing the FP and VR bits into the slot would keep both TBs but touches tb_lookup, the lookup gadgets and TB
invalidation for under 1%. Not done.
