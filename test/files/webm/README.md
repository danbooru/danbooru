Generated test files:

* `test-10x16000.webm`: `png/test-1x30000.png` converted with `ffmpeg -i test-1x30000.png -vf scale=10:16000 -c:v libvpx-vp9 -pix_fmt yuv420p test-10x16000.webm`, for extreme aspect ratios (#7118).
* `test-16000x10.webm`: the same, but with `-vf transpose=1,scale=16000:10`.
* `test-512x512-unknown-size.webm`: `test-512x512.webm` remuxed through a pipe with `ffmpeg -i test-512x512.webm -c copy -f webm file:/dev/stdout | cat`, so it has an unknown segment size and no cues, like WebMs recorded in browsers.
* `test-16x16-matroska.webm`: a 1-frame VP8 video (`ffmpeg -i test-16x16-one-frame-fake-duration.webm -c:v libvpx -r 30 -frames:v 1 frame.webm`) remuxed with `-c copy -f matroska`, so it's a Matroska file with a .webm extension.
* `test-16x16-vorbis.webm`: the same frame with 0.03 seconds of the Vorbis audio from `mp4/test-audio-vorbis.mp4` (`-map 0:v -map 1:a -c copy -t 0.03`).
* `test-16x16-two-audio-tracks.webm`: the same, but with the Opus audio from `test-silent-audio.webm` twice (`-map 0:v -map 1:a -map 1:a`).
* `test-16x16-audio-first.webm`: `test-16x16-vorbis.webm` with the audio track first (`-map 0:a -map 0:v -c copy`).
