Generated test files:

* `test-cmyk-profile.jpg`: a 64x48 gradient drawn with libvips, converted to CMYK with the naive formula C = (1 - R - K) /
  (1 - K), etc. It embeds a hand-written 4 KB CMYK profile that inverts the formula with a 5-point CLUT. The profile
  differs from libvips' built-in CMYK profile, so the colors are only right if the embedded profile is used.
* `test-arithmetic.jpg`: the same gradient in RGB, saved by MozJPEG with `cjpeg -arithmetic -quality 90`.
* `test-rotation-orientation-5.jpg`, `test-rotation-orientation-7.jpg`: the same gradient with the mirrored EXIF
  orientations 5 and 7, set with exiftool (#3692).
* `test-truncated.jpg`: a 512x512 greyscale gradient drawn with libvips, saved as a baseline JPEG at quality 10 and cut
  off at half its size, so it's corrupt but libvips decodes the first half of it.
