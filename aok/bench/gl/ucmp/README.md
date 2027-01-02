# Two fixes from UTM's open virglrenderer pull requests (2027-01-02, for build 19)

On emkey1/virglrenderer `aok-b19` (9496599b), over build 18's f31f8d92, each under its author's name:

- **utmapp/virglrenderer#5** (osy): an integer picked by a condition (TGSI UCMP) went through a float `mix()`, and ANGLE's
  Metal backend does not keep the bits. Firefox draws every CSS `mask-image` as its red channel, opaque (utmapp/UTM#8142).
- **utmapp/virglrenderer#4** (mizaimao): offers S3TC textures on ANGLE. **It does nothing in this app yet**, see below.
- utmapp/virglrenderer#1 (the pointer upside down) was in our source already.

`sim.sh LABEL UDID APP` runs `job.sh` in the Devuan ARM64 machine (Mesa 25.0.7, virgl) in a simulator. Build 18's app
against the same app with the new library, on MBP5:

| | build 18 | with the fixes |
|---|---|---|
| `vsel.c`: 18 integers, each picked both ways | 30 of 36 wrong | 0 of 36 wrong |
| Firefox, `mask.html` | masks dark red and black, white text red (`firefox-before.png`) | right (`firefox-after.png`) |
| S3TC: texels off by more than 3 | 0 | 0 |
| S3TC: a 1024x1024 upload and draw, DXT1 / 3 / 5 | 59 / 79 / 96 ms | 59 / 78 / 107 ms |
| `../ff/ffgl.c`, 23 fixed-function states | 21 draw | the same 21, the same colours |
| glmark2 `--validate`, off screen | 4 succeed, 23 fail | the same, scene by scene |

(glmark2's failures are there before the change too, and were not looked into.)

**Why S3TC changes nothing:** the guest's Mesa offers the formats in both and unpacks them on its own CPU. ANGLE (utmapp/WebKit
ed78ab6e) has the BC formats in its Metal format table only under `TARGET_OS_OSX || TARGET_OS_MACCATALYST`, so on iOS it
never lists the extensions the patch looks for. Newer ANGLE asks Metal instead (`supportsBCTextureCompression`, iOS 16.4).
It would take that change in our ANGLE, and a GPU that has them. Neither fix has run on an iPad.
