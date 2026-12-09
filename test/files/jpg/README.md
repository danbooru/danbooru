Generated test files:

* `test-cmyk-profile.jpg`: a 64x48 gradient drawn with libvips, converted to CMYK with the naive formula C = (1 - R - K) /
  (1 - K), etc. It embeds a hand-written 4 KB CMYK profile that inverts the formula with a 5-point CLUT. The profile
  differs from libvips' built-in CMYK profile, so the colors are only right if the embedded profile is used.
* `test-arithmetic.jpg`: the same gradient in RGB, saved by MozJPEG with `cjpeg -arithmetic -quality 90`.
