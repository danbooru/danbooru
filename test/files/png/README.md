Generated test files:

* `test-16bit.png`, `test-16bit-alpha.png`, `test-grey-16bit.png`, `test-16bit-p3-profile.png`, `test-p3-profile.png`,
  `test-wide-gamut-profile.png`, `test-grey-profile.png`: a 64x48 gradient drawn with libvips. The profiles are
  libvips' built-in Display P3 profile (CC0), a hand-written RGB profile with Adobe RGB primaries and gamma 2.2, and a
  hand-written gray profile with gamma 1.8.
* `test-grey-alpha.png`: the same gradient in greyscale, with an alpha gradient.
* `test-gamma-1.8.png`: the same gradient with a `gAMA` chunk of 1/1.8 and a `cHRM` chunk, but no color profile (#2870).
* `test-offset-canvas.png`: the same gradient with an `oFFs` offset inside a larger `vpAg` canvas (#7030).
* `test-1x30000.png`: a 1x30000 greyscale gradient, for extreme aspect ratios (#3570).
* `test-truncated.png`: a 512x512 greyscale gradient drawn with libvips, with its pixel data split into small `IDAT`
  chunks and cut off halfway, so it's corrupt but libvips decodes the first half of it.
