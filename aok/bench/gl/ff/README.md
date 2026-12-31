# Fixed-function GL games on virgl: they draw now (2026-12-20, simulator; 2026-12-31, the M4)

**On the M4's own GPU** (build 18, 2026-12-31): `ffipad.sh DEVICE LABEL` runs `ffgames.sh` in "GL Test ARM64"
(Devuan ARM64, Mesa 25.0.7) and photographs the iPad. Neverball, Chromium B.S.U., Armagetron and Blobby Volley (its own
counter: 75 fps) draw in the desktop, on virgl. Trigger Rally draws
its loading screen, which is as far as it was watched. Started the way a user does (setup-games.sh's launcher, with the
desktop's LIBGL_ALWAYS_SOFTWARE=1), all five run and draw. The app's memory peaked at 1.3 GB, with no sign of a leak.
A RISC-V machine was not tried on the iPad. So setup-games.sh puts all five on the GPU.

In October (an M4 iPad, the RISC-V "Devuan Ultimate") Neverball, Armagetron, Chromium B.S.U., Blobby
Volley and Trigger Rally drew black windows on virgl: virglrenderer wrote a vertex shader with an input
array, which ESSL (ANGLE's GLES 3.0) refuses ("'in' : cannot declare arrays of this qualifier").
setup-games.sh has kept those five in software on a VM since.

Rerun 2026-12-20 in this session's own simulator on MBP5 ("AOK ff", iPad Pro 13" M5, iOS 27), AOK VM as
installed in the graphics session's simulator, with **its stock virglrenderer** (UTM's, 5d26f605 code):

- `ffgl.c`: 23 fixed-function states drawn into an FBO with no window (EGL on GBM, a desktop GL 2.1
  compatibility context) and read back. All draw, on ARM64 and RISC-V Devuan (Mesa 25.0.7), except
  point sprites and edge-flag lines, which draw nothing at the centre pixel the test reads; the host
  logs no shader error for them, so probably the test, not virgl.
- The games themselves, 25 s each inside the Wayland desktop (labwc, `desktop`), SDL on Wayland and on
  Xwayland: Chromium B.S.U. (ARM64) and Blobby Volley (RISC-V, 75 fps; 5.5 in software in October) on
  screen, Armagetron's menu on screen. The host log (VIRGL_LOG_LEVEL=debug) has no compile error.

So the black windows don't reproduce on the current stack. Not run: Neverball and Trigger Rally, and
the M4's real GPU (the simulator's ANGLE is the same code on a different Metal device).

`virglrenderer-gles-vs-input-split.patch` (m6 ~/aok-vm-bench/virgl/src-ff, branch
aok-gles-vs-input-array, not pushed) is the fix for the October shader should it come back: on GLES each
location of a VS input array is an input of its own (in_N, as the host binds them) copied into a plain
array at main's start. It builds; with nothing producing the array it is untested.

Run: `ffsim.sh LABEL stock|ff` on MBP5 (~/aok-vm-bench/ffsim; FFNAME/FFSRC for another machine, e.g.
"Devuan Ultimate RISC-V.utm"); prints the job log and the host log's shader errors.
