Generated test files:

* `test-512x512-unknown-size.webm`: `test-512x512.webm` remuxed through a pipe with `ffmpeg -i test-512x512.webm -c copy -f webm file:/dev/stdout | cat`, so it has an unknown segment size and no cues, like WebMs recorded in browsers.
