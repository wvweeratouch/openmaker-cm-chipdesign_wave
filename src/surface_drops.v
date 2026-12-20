/*
 * Surface wave + drops: three ripple sources drift across a water surface.
 * Flip ui_in[0] and a drop falls somewhere random: its own rings, a splash of noise, a low thump.
 * Workshop repo copy: the top is named in info.yaml, hvsync_generator comes from src/hvsync_generator.v.
 * To try it in https://vga-playground.com/ give the top its playground name again (tt_um_vga_example).
 *
 * ui_in[0] = drop   (every flip drops one; the playground buttons are switches, so each click counts)
 * ui_in[1] = freeze the surface    ui_in[2] = lava palette    ui_in[3] = mute the sea wash
 *
 * Sound: 1 bit on uio_out[7] (the Tiny Tapeout Audio PMOD pin). Same trick as the "Drop" demo music:
 * every scanline is cut into slots, one per voice, and how much of its slot a voice fills is its volume.
 *   x   0..123  sea wash   slow noise, swelling up and down with the waves
 *   x 128..375  splash     fast noise burst, about 1/4 s
 *   x 384..507  thump      60 Hz square (top half of the screen = high), about 1/2 s
 *   x 512..567  bloop      short tone gliding up, about 1/8 s
 *
 * Written to be chip-real: one clock everywhere (frame and line steps are enables, not clocks),
 * the switches go through a 2-flop synchroniser, every register has a reset,
 * no multiplier, divider or RAM; the only table is the 8-colour palette.
 *
 * Built on the Tiny Tapeout VGA example by Uri Shaked (Apache-2.0).
 * Sound slots after the "Drop" demo music by Renaldas Zioma and Erik Hemming (Apache-2.0).
 */

`default_nettype none

module tt_um_vga_wave(
  input  wire [7:0] ui_in,    // Dedicated inputs
  output wire [7:0] uo_out,   // Dedicated outputs
  input  wire [7:0] uio_in,   // IOs: Input path
  output wire [7:0] uio_out,  // IOs: Output path
  output wire [7:0] uio_oe,   // IOs: Enable path (active high: 0=input, 1=output)
  input  wire       ena,      // always 1 when the design is powered, so you can ignore it
  input  wire       clk,      // clock
  input  wire       rst_n     // reset_n - low to reset
);

  // VGA signals
  wire hsync;
  wire vsync;
  wire [1:0] R;
  wire [1:0] G;
  wire [1:0] B;
  wire video_active;
  wire [9:0] pix_x;
  wire [9:0] pix_y;
  wire sound;

  // TinyVGA PMOD
  assign uo_out = {hsync, B[0], G[0], R[0], vsync, B[1], G[1], R[1]};

  // Audio PMOD on uio[7]; the other uio pins stay inputs
  assign uio_out = {sound, 7'b0000000};
  assign uio_oe  = 8'b1000_0000;

  // Suppress unused signals warning
  wire _unused_ok = &{ena, ui_in[7:4], uio_in};

  hvsync_generator hvsync_gen(
    .clk(clk),
    .reset(~rst_n),
    .hsync(hsync),
    .vsync(vsync),
    .display_on(video_active),
    .hpos(pix_x),
    .vpos(pix_y)
  );

  // ---- steps: one clk pulse at the start of every frame / every scanline
  wire frame_tick = (pix_x == 10'd0) && (pix_y == 10'd0);
  wire line_tick  = (pix_x == 10'd0);

  // ---- switches from outside the chip: two flip-flops in a row before anyone uses them
  reg [3:0] sw_meta, sw;
  always @(posedge clk) begin
    if (~rst_n) begin
      sw_meta <= 4'b0000;
      sw      <= 4'b0000;
    end else begin
      sw_meta <= ui_in[3:0];
      sw      <= sw_meta;
    end
  end

  // ---- random bits: 16-bit LFSR (x^16 + x^14 + x^13 + x^11 + 1), one step every clock
  reg [15:0] lfsr;
  always @(posedge clk) begin
    if (~rst_n)
      lfsr <= 16'hACE1;
    else
      lfsr <= {lfsr[14:0], lfsr[15] ^ lfsr[13] ^ lfsr[12] ^ lfsr[10]};
  end

  // ---- time: +1 per frame, 60 per second (like uTime in a shader)
  reg [9:0] t;
  always @(posedge clk) begin
    if (~rst_n)
      t <= 10'd0;
    else if (frame_tick && ~sw[1])
      t <= t + 10'd1;
  end

  // ---- drops: two slots used in turn; the switch is read once per frame (that is the debounce)
  reg       sw0_last;
  reg       next_b;
  reg       a_on, b_on;
  reg [6:0] a_age, b_age;
  reg [9:0] a_x, b_x;
  reg [8:0] a_y, b_y;

  wire drop_now = frame_tick && (sw[0] != sw0_last);

  // where it lands: x 64..575, y 48..430 (two random numbers added, so drops favour the middle)
  wire [9:0] rx = 10'd64 + {1'b0, lfsr[8:0]};
  wire [8:0] ry = 9'd48 + {1'b0, lfsr[15:8]} + {2'b00, lfsr[6:0]};

  always @(posedge clk) begin
    if (~rst_n) begin
      sw0_last <= 1'b0;
      next_b   <= 1'b0;
      a_on <= 1'b0;  a_age <= 7'd0;  a_x <= 10'd0;  a_y <= 9'd0;
      b_on <= 1'b0;  b_age <= 7'd0;  b_x <= 10'd0;  b_y <= 9'd0;
    end else if (frame_tick) begin
      sw0_last <= sw[0];
      // live drops get older; a drop is gone when its age counter is full (~2 s)
      if (a_on) begin
        a_age <= a_age + 7'd1;
        if (&a_age) a_on <= 1'b0;
      end
      if (b_on) begin
        b_age <= b_age + 7'd1;
        if (&b_age) b_on <= 1'b0;
      end
      // a new drop takes the next slot (written last, so it wins over the ageing above)
      if (drop_now) begin
        if (next_b) begin
          b_x <= rx;  b_y <= ry;  b_age <= 7'd0;  b_on <= 1'b1;
        end else begin
          a_x <= rx;  a_y <= ry;  a_age <= 7'd0;  a_on <= 1'b1;
        end
        next_b <= ~next_b;
      end
    end
  end

  // ---- triangle wave 0..511..0 from a 10-bit counter: sources glide back and forth
  function [8:0] tri10(input [9:0] n);
    tri10 = n[9] ? ~n[8:0] : n[8:0];
  endfunction

  // ---- distance without a multiplier or square root:
  //      max(dx,dy) + 3/8 min(dx,dy), only shifts and adds (rings come out octagonal-round)
  function [10:0] distance(input [9:0] ax, input [9:0] ay, input [9:0] bx, input [9:0] by);
    reg [9:0] dx, dy, mx, mn;
    begin
      dx = (ax > bx) ? ax - bx : bx - ax;
      dy = (ay > by) ? ay - by : by - ay;
      mx = (dx > dy) ? dx : dy;
      mn = (dx > dy) ? dy : dx;
      distance = {1'b0, mx} + ({1'b0, mn} >> 2) + ({1'b0, mn} >> 3);
    end
  endfunction

  // ---- one ripple height 0..127: triangle of the phase = a cheap sine,
  //      then fade with distance (subtract distance/8, never below 0)
  function [6:0] height(input [7:0] ph, input [7:0] fade);
    reg [6:0] h;
    begin
      h      = ph[7] ? ~ph[6:0] : ph[6:0];
      height = ({1'b0, h} > fade) ? h - fade[6:0] : 7'd0;
    end
  endfunction

  // ---- one drop, 0..254: the front moves out 2 px per frame, crests 32 px apart,
  //      only the 64 px behind the front move, fading behind the front and with age
  function [7:0] ring(input [10:0] d, input [6:0] age, input on);
    reg [8:0] rad, behind, fade;
    reg [7:0] ph;
    reg [6:0] h;
    begin
      rad    = {1'b0, age, 1'b0};
      behind = rad - d[8:0];
      ph     = {behind[4:0], 3'b000};
      h      = ph[7] ? ~ph[6:0] : ph[6:0];
      fade   = {2'b00, behind[6:1]} + {2'b00, age};
      if (on && (d <= {2'b00, rad}) && (behind < 9'd64) && ({2'b00, h} > fade))
        ring = {h - fade[6:0], 1'b0};
      else
        ring = 8'd0;
    end
  endfunction

  // ---- where the three sources are this frame
  wire [8:0] tr0 = tri10(t);
  wire [8:0] tr1 = tri10(t + 10'd300);
  wire [8:0] tr2 = tri10(t + 10'd512);
  wire [8:0] tr3 = tri10({t[8:0], 1'b0});   // twice as fast
  wire [8:0] tr4 = tri10(t + 10'd700);

  wire [9:0] s1x = 10'd96  + ({1'b0, tr0} >> 1);   //  96..351
  wire [9:0] s1y = 10'd100 + ({1'b0, tr1} >> 2);   // 100..227
  wire [9:0] s2x = 10'd560 - ({1'b0, tr2} >> 2);   // 433..560
  wire [9:0] s2y = 10'd360 - ({1'b0, tr3} >> 2);   // 233..360
  wire [9:0] s3x = 10'd140;
  wire [9:0] s3y = 10'd380 + ({1'b0, tr4} >> 3);   // 380..443

  wire [10:0] d1 = distance(pix_x, pix_y, s1x, s1y);
  wire [10:0] d2 = distance(pix_x, pix_y, s2x, s2y);
  wire [10:0] d3 = distance(pix_x, pix_y, s3x, s3y);
  wire [10:0] da = distance(pix_x, pix_y, a_x, {1'b0, a_y});
  wire [10:0] db = distance(pix_x, pix_y, b_x, {1'b0, b_y});

  // ---- phase = distance x (256 / wavelength) - time x speed, kept to 8 bits; rings travel outward
  wire [7:0] ph1 = {d1[4:0], 3'b000} - {t[5:0], 2'b00};                            // wavelength 32 px
  wire [7:0] ph2 = {d2[4:0], 3'b000} + {d2[5:0], 2'b00} - {t[5:0], 2'b00};         // wavelength ~21 px
  wire [7:0] ph3 = {d3[5:0], 2'b00}  - {t[6:0], 1'b0};                             // wavelength 64 px

  // ---- interference: the surface at half strength, the drops on top
  wire [6:0] h1 = height(ph1, d1[10:3]);
  wire [6:0] h2 = height(ph2, d2[10:3]);
  wire [6:0] h3 = height(ph3, d3[10:3]);
  wire [8:0] calm = {2'b00, h1} + {2'b00, h2} + {2'b00, h3};   // 0..381
  wire [9:0] total = {2'b00, calm[8:1]} + {2'b00, ring(da, a_age, a_on)} + {2'b00, ring(db, b_age, b_on)};
  wire [7:0] level = (total > 10'd255) ? 8'd255 : total[7:0];
  wire [4:0] lvl = level[7:3];                                  // 32 brightness levels
  wire _unused_bits = &{calm[0], level[2:0]};

  // ---- 2x2 ordered dither: 8 palette steps look like ~30 on a 64-colour screen
  wire [1:0] bayer = {pix_x[0] ^ pix_y[0], pix_y[0]};
  wire [2:0] base  = lvl[4:2];
  wire [2:0] shade = (lvl[1:0] > bayer && base != 3'd7) ? base + 3'd1 : base;

  // ---- water palette {R,G,B}, 2 bits each: deep navy -> cyan -> white crest
  reg [5:0] water;
  always @(*) begin
    case (shade)
      3'd0:    water = 6'b00_00_01;
      3'd1:    water = 6'b00_00_10;
      3'd2:    water = 6'b00_01_10;
      3'd3:    water = 6'b00_01_11;
      3'd4:    water = 6'b00_10_11;
      3'd5:    water = 6'b01_10_11;
      3'd6:    water = 6'b10_11_11;
      default: water = 6'b11_11_11;
    endcase
  end

  // ---- lava: swap red and blue
  wire [5:0] rgb = sw[2] ? {water[1:0], water[3:2], water[5:4]} : water;

  assign {R, G, B} = video_active ? rgb : 6'b00_00_00;

  // ======================= sound =======================

  // ---- the drop's sound clock: frames since the last drop, stops at 31 (~1/2 s)
  reg [4:0] snd_age;
  always @(posedge clk) begin
    if (~rst_n)
      snd_age <= 5'd31;
    else if (frame_tick) begin
      if (drop_now)
        snd_age <= 5'd0;
      else if (snd_age != 5'd31)
        snd_age <= snd_age + 5'd1;
    end
  end

  wire [4:0] env_thump  = 5'd31 - snd_age;                                   // 31..0 over 1/2 s
  wire [4:0] env_splash = snd_age[4] ? 5'd0 : 5'd31 - {snd_age[3:0], 1'b0}; // 31..1 over 1/4 s
  wire [2:0] env_bloop  = snd_age[4:3] == 2'b00 ? 3'd7 - snd_age[2:0] : 3'd0;  // 7..0 over 1/8 s

  // ---- noise: re-rolled from the LFSR every 3rd line (splash) and every 12th line (sea wash, lower)
  reg [1:0] n_cnt;
  reg [1:0] n_slow;
  reg       noise_fast, noise_slow;
  // ---- bloop: square wave toggled every (period) lines; period shrinks, so the pitch climbs
  reg [4:0] tone_cnt;
  reg       tone;
  wire [4:0] tone_period = 5'd6 + {1'b0, env_bloop, 1'b0};     // 20 -> 6 lines: ~750 Hz -> ~2.2 kHz

  always @(posedge clk) begin
    if (~rst_n) begin
      n_cnt <= 2'd0;  n_slow <= 2'd0;
      noise_fast <= 1'b0;  noise_slow <= 1'b0;
      tone_cnt <= 5'd0;  tone <= 1'b0;
    end else if (line_tick) begin
      if (n_cnt == 2'd2) begin
        n_cnt      <= 2'd0;
        noise_fast <= noise_fast ^ lfsr[0];
        n_slow     <= n_slow + 2'd1;
        if (n_slow == 2'd3) noise_slow <= noise_slow ^ lfsr[7];
      end else
        n_cnt <= n_cnt + 2'd1;

      if (tone_cnt >= tone_period) begin
        tone_cnt <= 5'd0;
        tone     <= ~tone;
      end else
        tone_cnt <= tone_cnt + 5'd1;
    end
  end

  // ---- sea wash volume swells with a slow triangle of time (~4 s up, ~4 s down), never fully silent
  wire [4:0] swell = t[8] ? ~t[7:3] : t[7:3];
  wire [4:0] env_wash = (swell < 5'd6) ? 5'd6 : swell;

  wire square60hz = (pix_y < 10'd262);   // high for the top half of the frame = a 60 Hz square

  wire wash   = ~sw[3] & noise_slow & (pix_x < {3'b000, env_wash, 2'b00});
  wire splash = noise_fast & (pix_x >= 10'd128) & (pix_x < 10'd128 + {2'b00, env_splash, 3'b000});
  wire thump  = square60hz & (pix_x >= 10'd384) & (pix_x < 10'd384 + {3'b000, env_thump, 2'b00});
  wire bloop  = tone & (pix_x >= 10'd512) & (pix_x < 10'd512 + {4'b0000, env_bloop, 3'b000});

  assign sound = wash | splash | thump | bloop;

endmodule
