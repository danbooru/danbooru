Generated test files:

* `test-1x16500.gif`: a 1x16500 greyscale gradient, taller than 16383px (#4888).
* `test-frame-outside-screen.gif`: a 64x48 greyscale gradient in a frame bigger than the GIF's 32x24 logical screen
  (#4658).

Both were written by hand, with uncompressed LZW data.

* `test-6000x4000.gif`: `png/test-6000x4000.png` converted with ImageMagick's `convert -strip`.
* `test-static-32x32-interlaced.gif`: `test-static-32x32.gif` converted with ImageMagick's `convert -strip -interlace GIF`.
