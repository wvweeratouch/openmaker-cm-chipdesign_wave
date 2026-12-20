<!---

This file is used to generate your project datasheet. Please fill in the information below and delete any unused
sections.

You can also include images in this folder and reference them in the markdown. Each image must be less than
512 kb in size, and the combined size of all images must be less than 1 MB.
-->

## How it works

A water surface drawn straight to VGA (640x480, 60 Hz), with no frame buffer: every pixel's colour is worked out while the beam passes it.
Three ripple sources drift across the screen and interfere. Flipping ui_in[0] drops a stone at a random spot (from a 16-bit LFSR):
its rings move out 2 px per frame and fade after about 2 seconds. Two drops can be on screen at once.

Distance uses max + 3/8 min (shifts and adds only), a triangle wave stands in for sine, and a 2x2 ordered dither stretches the
8-colour water palette. The sound is one bit on uio[7]: each scanline is split into slots (sea wash, splash, thump, bloop) and the
width each voice fills in its slot is its volume.

## How to test

Connect a TinyVGA PMOD to the outputs and an Audio PMOD to uio. Flip ui_in[0] to drop a stone. ui_in[1] freezes the surface,
ui_in[2] swaps to a lava palette, ui_in[3] mutes the sea wash.

## External hardware

TinyVGA PMOD (uo), Audio PMOD (uio[7]).

