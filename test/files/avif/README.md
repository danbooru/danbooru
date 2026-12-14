Test file sources:

* https://github.com/link-u/avif-sample-images
* https://github.com/AOMediaCodec/av1-avif/tree/master/testFiles
* https://github.com/AOMediaCodec/libavif/tree/main/tests/data
* https://colinbendell.github.io/webperf/animated-gif-decode/avif.html
* https://0xc0000054.github.io/pdn-avif/using-image-grids.html

Generated test files:

* `test-6000x4000.avif`: `png/test-6000x4000.png` encoded with `ffmpeg -c:v libaom-av1 -still-picture 1 -crf 50 -pix_fmt yuv420p`.
* `test-6000x4000-10bit.avif`: the same, with `-pix_fmt yuv420p10le`.
