# The workload suite under Linux (2026-12-02)

What `bench-pm/ws` is for Mac OS X, for the Arm, x86 and RISC-V engines: 19 jobs in the bench images (Alpine),
each with a checksum. `lws.sh TAG ROUNDS ARCH NAME=BINARY:ENV ...` runs on the host, `lws-guest.sh` in the guest,
`lwssum.py FILE` sums up. It uses the image's own files plus a second cpio, so nothing is rebuilt.

## At least 4096 TLB entries in a table in use (`floor*.txt`, MBP5, three interleaved rounds)

Time against the engine without it, geometric mean over the suite, checksums the same in every run:

| | one CPU, 1024 | one CPU, 4096 | two CPUs, 4096 | two CPUs, 8192 |
|---|---|---|---|---|
| ARM64 | 0.970 | 0.946 | 0.954 | 0.950 |
| x86-64 | 0.978 | 0.966 | 0.982 | 0.983 |
| RISC-V | 0.979 | 0.964 | 0.962 | 0.956 |

Most of it is xz and sort. Gates (`flush-gates.sh`, the four front ends): every transcript identical.
