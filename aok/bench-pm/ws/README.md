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
