# AOK VM: what is open

Only what is open, one line or a few each; take an entry out when it is done. How things were done and measured is in
`HISTORY.md` (search it for the words in **bold**), in the READMEs under `aok/bench` and in the commits. "The user" is
the maintainer; MBP5 cross-builds the engines, the Air signs, the M4 and the A10X are the test iPads.

## Build 18 (in progress; the user, 2026-12-31: "work through all of the bugs before doing the actual release")

Build 17 was archived 2026-12-18 and is replaced by this one. In it so far: the engine of `ENGINE` (QEMU 11.1.5, Mac OS X
waking from sleep, four CPUs, the Core99 NVRAM, 60 Hz 2D), our libslirp, virglrenderer and MoltenVK (`LIBS`), and the
pointer fixes.

- **Check on the iPads:** every engine's machine starts; save and restore; port forwards over the USB cable, and six
  connections at once; Mac OS X waking on a tap; Leopard with four CPUs, and brew without the CFGetHostUUID lines.
- **Leopard's arrow gone** on the virtio display: fixed in the driver (`macosx-virtio`, 32ec3fb8). Install the new kext on
  the M4's Leopard, set VirtioGPUHardwareCursor back to 1, and look.
- **Pointer:** the dot in a text console (filmed in the simulator, `bench/release-check`) with a real trackpad.
- **Save and restore of Mac OS 9, Tiger and Leopard** on this build (Alpine and ReactOS came back in the simulator).
- **Fixed-function GL games** (Neverball, Trigger Rally; Chromium B.S.U., Armagetron and Blobby draw in the simulator): on
  the M4's real GPU, then setup-games.sh may put the five on the GPU (`bench/gl/ff`).
- **Release notes** are written ("New in build 18"). Check on an iPad what they claim, and take out what does not hold.
- **virglrenderer's two fixes for Mac OS X guests** (`macosx-virtio/host`) are in the app and not on the fork: push
  `aok-be-argb` to emkey1/virglrenderer and point `patches/sources` at it (needs the user's word).

## Bugs

- **OpenBIOS prompt instead of a boot** (`\\:tbxi` not found) now and then on mac99, more often on a busy host. Suspect:
  OpenBIOS's hfsp_files_open does not zero its hfspfile.
- **A machine with no disk** (the AOK consoles) fails its auto-save in the background every time, with a misleading
  error in debug.log ("Parameter 'command.return[0]' is missing").
- **A failed restore** forgets the saved state. Decide whether it should be kept.
- **QEMUKit ends the app on a QEMU event it cannot parse.** No machine we make sends one; drop such events instead.
- **ReactOS wrote nothing on COM1** on an iPad with build 11's gadgets, and does since 11adf734f6; what fixed it is not
  known (`reactos/serial-bisect`, needs the M4).
- **A second machine started on one engine** (build 10's crash) is refused now; how the app got there is not known.
- **Vulkan programs that present** fail on venus unless Mesa copies (MESA_VK_WSI_DEBUG=sw): buffers are shared as
  dma-bufs, which Darwin lacks. An IOSurface handle would be the fix.
- **glmark2-drm** ends with "Failed to set crtc: -22" on screen.
- **Older PowerPC gadgets** (fsqrt, lwarx, dcbz, mftb) run on every CPU model, where some models should trap.
- **IRETD to 32-bit code** with a null DS does not fault as the hardware does (x86, needs hflags bits).
- **labwc:** a tap on "Applications" closes the menu instead of opening it.
- **"Arch is slow after Welcome"** (Discord, iPhone 11): not reproduced; waiting for the build, cores and timings.

## Mac OS X graphics (`macosx-virtio/README.md`)

1. Leopard's figures on an iPad; submissions that do not wait for the host.
2. Tiger's offsets.
3. `GL_COMBINE`, more than two textures, 3D and cube textures, reading depth back.
4. Fragment programs and GLSL (Core Image, the Dashboard ripple): the large part.
5. Gamma and the 8-bit CLUT are ignored; only 32-bit depth is offered.

## Upstream

- **tctiSH/qemu#11** is approved and green (2026-12-31) and waits for its merge. Then rebase the A64 branches
  (`rcg-a64-skeleton`, `-integer`, `-cond`, `-ldst` on emkey1/qemu), shorten the generator's long SRC line in the first,
  test again (`bench/a64rcg`), and open each at the user's yes. AOK VM keeps its own engine whatever RCG becomes.
- **QEMU 11.2:** utmapp/qemu moved to it on 2026-12-24 with some 20 fixes (virtio-gpu fence order and blob-unmap stalls,
  VGA shown until a scanout, spice-display-metal's blit bounds). Decide whether and when to follow.
- **Not taken so far:** UTM's PowerPC defaults, virtio-scsi on ARM64 virt, Secure Boot keys only where supported,
  `__MACOSX` in downloads, the warning for custom arguments in a download, Shortcuts' Pause saving state, the terminal's
  defaults; GLib's descriptors from 1024 up and osxaudio's deadlock, which need the sysroot (hashes: HISTORY, "Seen and
  not taken").
- **arm-gicv3-its' ITT entry size:** UTM's is 16 bytes, for Windows on ARM; ours 12. Changing it breaks saved ARM64 states.
- **For QEMU itself**, at the user's word: the MXCSR #GP and #UD fixes, SSE's NaN rule, the monitor deadlock.

## Speed

- **PowerPC:** a second round of fused pairs from new counts; the suite on two CPUs, and what four CPUs gain; side exits
  for backward bc only (`bench-pm/bcgo`); TLB refills (about 4%).
- **x86:** MMX, the 0x67 forms, BCD, string insns without rep, int/sysenter/sysexit, segment loads, sti;ret, 8-bit
  adc/sbb. **ARM64:** LSE atomics, pointer-authentication hints and BTI branches with `-cpu max`.
- **Deep forwarding** has not been timed on an iPad.

## ReactOS and Windows XP

- **A GL pass-through device** for ReactOS (from kjliew/qemu-3dfx; plan and risks in HISTORY, "a GL pass-through device").
- **Windows XP** itself has never been tried: the disc is the user's to supply.
- To see on an iPad: sound, "Get Programs" over its network, RAPPS.
- What its streams still hand to TCG: sysenter/sysexit, sti before them, segment moves, 16-bit operand forms.

## The app and its machines

- **Engines built by Xcode, the sysroot from source.** The sysroot is UTM's CI artifact (run 36090554968), which GitHub
  deletes after 90 days; copies are on MBP5 and the Air. CI could make releases after that.
- **One pipeline** for AOK-Workstation's root and AOK VM's disk of a distribution.
- **UTM's name** is still in settings, About, the documentation links, the App Group and the gallery link (`utm://`).
- **/AOK/persist** seen from both apps on one iPad; memory sizing on a 2 GB device; a real AltStore install.
- **"Designed for iPad" on a Mac:** off in UTM's target, untried.
- **Shared code:** AOK-Workstation and the engine each have the pair-fusing pass and the x87 decode tables. OpenMinis'
  arm64 files are GPLv3 and may not go into QEMU.

## The user's to do

- Test machines to delete: "Tiny Core Linux 17.1" and "Tiny Core Trim Test" on the A10X, "KolibriOS Extras test" on the M4.
- `~/aok-vm-work/m4-tiger-before-1128.qcow2` on the Air (4.9 GB): kept until the user says it can go.
