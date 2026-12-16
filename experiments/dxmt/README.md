# DXMT driver experiment

This test uses a disposable copy of the 0.5.2 Apple Silicon preview.
The [baseline run](https://github.com/b9nnpnvrdm-wq/WinBridge/actions/runs/49751487743)
could not create a WineD3D OpenGL context on Apple's paravirtual graphics
device. The runner listed no Apple7 family support. This cannot predict M4
performance.

The [graphics workflow](../../.github/workflows/mac-graphics.yml) can test a
bundled preview by tag or the pinned DXMT experiment. The experimental path
always uses the matching 0.5.2 source and binaries. The patch is compiled
into a separate winemac driver and only installed in the runner's temporary
directory. No DXMT files are shipped in the app.

[DXMT v0.81](https://github.com/3Shain/dxmt/releases/tag/v0.81) looks for
a [driver function table and a four-pointer window layout](https://github.com/3Shain/dxmt/blob/v0.81/src/winemetal/unix/winemetal_unix.c).
[Wine 11](https://github.com/wine-mirror/wine/blob/wine-11.0/dlls/winemac.drv/macdrv.h)
has geometry where DXMT expects a view. The two code fragments provide
a version-specific snapshot of a top-level window and its content view.
This experiment only targets the top-level swap chain in the test. It
does not implement general child windows, DPI or lifecycle handling.
Do not install this driver in an existing app or assume binary compatibility
with other Wine or DXMT versions.

Wine and DXMT are LGPL-2.1-or-later. The Wine driver additions here use the
same license. The matching Wine source archive is attached to the
[base preview](https://github.com/b9nnpnvrdm-wq/WinBridge/releases/tag/preview-9f85bb29e22e).
