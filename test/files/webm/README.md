Generated test files:

* `test-10x16000.webm`: `png/test-1x30000.png` converted with `ffmpeg -i test-1x30000.png -vf scale=10:16000 -c:v libvpx-vp9 -pix_fmt yuv420p test-10x16000.webm`, for extreme aspect ratios (#7118).
* `test-16000x10.webm`: the same, but with `-vf transpose=1,scale=16000:10`.
* `test-512x512-unknown-size.webm`: `test-512x512.webm` remuxed through a pipe with `ffmpeg -i test-512x512.webm -c copy -f webm file:/dev/stdout | cat`, so it has an unknown segment size and no cues, like WebMs recorded in browsers.
