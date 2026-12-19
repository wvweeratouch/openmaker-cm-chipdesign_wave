<!---

This file is used to generate your project datasheet. Please fill in the information below and delete any unused
sections.

You can also include images in this folder and reference them in the markdown. Each image must be less than
512 kb in size, and the combined size of all images must be less than 1 MB.
-->

## How it works

This project generates a 640x480 VGA timing signal and a color test pattern.
The hsync and vsync outputs identify the horizontal and vertical scan timing,
while the R, G, and B outputs provide the pixel color. The vertical position
controls red, and the horizontal position controls green and blue.

## How to test

Apply a 25 MHz clock and release reset. Connect the output pins to a VGA display
through a compatible TinyVGA PMOD or equivalent level-appropriate PMOD. The
display should show a stable moving color pattern without tearing.

## External hardware

TinyVGA PMOD or a VGA display with suitable PMOD adapters.

