Test file sources:

* https://danbooru.donmai.us/posts/2878908 (https://twitter.com/chan_co/status/913025965604749314)
* https://danbooru.donmai.us/posts/4270949 (https://twitter.com/chrone_co/status/1342709028401643520)
* https://danbooru.donmai.us/posts/5152189 (https://twitter.com/001_31_/status/1491405055563792386)
* https://github.com/jursonovicst/gradient/blob/master/player_validation_sequences/test_yuv420p10le_x265.mp4
* test-16x16-fractional-aspect.mp4: generated with ffmpeg as a 16x16 1-frame H.264 video with `-aspect 32:27`.
* test-16x16-near-square-aspect.mp4: generated with ffmpeg as a 16x16 1-frame H.264 video with `-aspect 33:32`.
* test-64x48-quicktime.mp4: generated with ffmpeg from `png/test-p3-profile.png` as a 1-frame H.264 video with `-f mov`, so its major brand is `qt  `.
* test-64x48-cover-art.mp4: generated with ffmpeg as a 1-frame H.264 video with `png/test-grey-profile.png` attached as a cover image (`-disposition:v:1 attached_pic`).
* test-300x300-audio-first.mp4: `test-300x300.mp4` with 0.1 seconds of the audio from `test-audio.mp4` as its first track (`-map 1:a -map 0:v -c copy -t 0.1`).
