# Leopard's "CFGetHostUUID: failed to get platform UUID": an unfinished try (2026-12-19)

xnu 1228's IOPlatformExpert::registerNVRAMController publishes the platform UUID from /options
"platform-uuid", but only once an NVRAM driver registers. `nvuuid.diff` puts a "common" (0x71)
partition with `platform-uuid` (QEMU's -uuid, 0xFF-escaped) into mac_nvram.c's OS X bank. It boots,
but nothing changes: in the guest AppleCore99NVRAM loads and no IODTNVRAM appears (`nvram -p`:
error -536870201). The driver rejects QEMU's NVRAM, likely because a real Core99 has flat flash
(two 8 KB banks, AMD flash commands) where QEMU's mac99 has 8 KB interleaved (it_shift 1).
A fix is engine work: flat 16 KB NVRAM with FW_CFG_PPC_NVRAM_FLAT set and the flash commands.
The message itself is harmless.
