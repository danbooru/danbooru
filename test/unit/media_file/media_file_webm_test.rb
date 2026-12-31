require "test_helper"

class MediaFileWebmTest < ActiveSupport::TestCase
  context "Previews" do
    should "be generated properly" do
      should_generate_previews(
        "webm",
        "test/files/webm/test-10x16000.webm" => [1, 150, "8684f239249f31a8a9cac7ea72d55612"],
        "test/files/webm/test-16000x10.webm" => [150, 1, "2211a15362ed5b03f623b414a50c9231"],
        "test/files/webm/test-16x16-audio-first.webm" => [150, 150, "055cb014d1107a31e3f2778802033716"],
        "test/files/webm/test-16x16-display-unit.webm" => [150, 86, "a2a175fbcbb1ab51982134432547682c"],
        "test/files/webm/test-16x16-extreme-aspect.webm" => [150, 15, "16feb2d719f0fec27d76a7588b74c175"],
        "test/files/webm/test-16x16-fake-dimensions.webm" => [150, 150, "055cb014d1107a31e3f2778802033716"],
        "test/files/webm/test-16x16-fake-duration.webm" => [150, 150, "055cb014d1107a31e3f2778802033716"],
        "test/files/webm/test-16x16-matroska.webm" => [150, 150, "055cb014d1107a31e3f2778802033716"],
        "test/files/webm/test-16x16-one-frame-fake-duration.webm" => [150, 150, "055cb014d1107a31e3f2778802033716"],
        "test/files/webm/test-16x16-squished-aspect.webm" => [28, 150, "ef5997ce5e02d70b6d24fe22bb88d42c"],
        "test/files/webm/test-16x16-two-audio-tracks.webm" => [150, 150, "055cb014d1107a31e3f2778802033716"],
        "test/files/webm/test-16x16-vorbis.webm" => [150, 150, "055cb014d1107a31e3f2778802033716"],
        "test/files/webm/test-512x512-fake-dimensions.webm" => [150, 150, "63fd4ca2f76cdb1dc548bff4c11d2028"],
        "test/files/webm/test-512x512-anamorphic.webm" => [150, 75, "411563e4f0c5065b011fe2d35c327316"],
        "test/files/webm/test-512x512-unknown-size.webm" => [150, 150, "63fd4ca2f76cdb1dc548bff4c11d2028"],
        "test/files/webm/test-512x512.webm" => [150, 150, "63fd4ca2f76cdb1dc548bff4c11d2028"],
        "test/files/webm/test-aac.webm" => [150, 84, "06144114b871a49c730b784edc1fa06a"],
        "test/files/webm/test-audio.webm" => [150, 84, "84faa5e35d23bdb816e05de0439c9b43"],
        "test/files/webm/test-av1.webm" => [150, 150, "7c08117771396820b735019653a6c96f"],
        "test/files/webm/test-gbrp-vp9.webm" => [150, 150, "eb80127d1ae337766fd2dedfecfeb564"],
        "test/files/webm/test-hevc.webm" => [150, 150, "dcb88d2ab37b2fadac1461c5b585d86b"],
        "test/files/webm/test-silent-audio.webm" => [150, 150, "63fd4ca2f76cdb1dc548bff4c11d2028"],
        "test/files/webm/test-yuv420p10le-vp9.webm" => [150, 100, "259fd7b09eae52fbb2d659ae0cbded79"],
      )
    end

    should "be generated properly as WebP" do
      should_generate_previews(
        "webm",
        format: :webp,
        "test/files/webm/test-10x16000.webm" => [1, 720, "13ca57fdbfd3f3faa77a1040704d2fd4"],
        "test/files/webm/test-16000x10.webm" => [720, 1, "750b08eeef66a2d8d7b28afd783698ba"],
        "test/files/webm/test-16x16-audio-first.webm" => [720, 720, "eb841adf1af19caa8185e672e7c197cf"],
        "test/files/webm/test-16x16-display-unit.webm" => [720, 411, "e4e176123069ff93a78c5812e5ce2989"],
        "test/files/webm/test-16x16-extreme-aspect.webm" => [720, 72, "898874ff7f747c785913f1d19913e3a0"],
        "test/files/webm/test-16x16-fake-dimensions.webm" => [720, 720, "eb841adf1af19caa8185e672e7c197cf"],
        "test/files/webm/test-16x16-fake-duration.webm" => [720, 720, "eb841adf1af19caa8185e672e7c197cf"],
        "test/files/webm/test-16x16-matroska.webm" => [720, 720, "eb841adf1af19caa8185e672e7c197cf"],
        "test/files/webm/test-16x16-one-frame-fake-duration.webm" => [720, 720, "eb841adf1af19caa8185e672e7c197cf"],
        "test/files/webm/test-16x16-squished-aspect.webm" => [135, 720, "54fa92e27fa942f3e3a0bc2ff905c87e"],
        "test/files/webm/test-16x16-two-audio-tracks.webm" => [720, 720, "eb841adf1af19caa8185e672e7c197cf"],
        "test/files/webm/test-16x16-vorbis.webm" => [720, 720, "eb841adf1af19caa8185e672e7c197cf"],
        "test/files/webm/test-512x512-anamorphic.webm" => [720, 360, "ed13ad8fcb48effc25d8a7a16d9c8ec9"],
        "test/files/webm/test-512x512-fake-dimensions.webm" => [720, 720, "3f474891c1a7f020be95c0d110480a65"],
        "test/files/webm/test-512x512-unknown-size.webm" => [720, 720, "3f474891c1a7f020be95c0d110480a65"],
        "test/files/webm/test-512x512.webm" => [720, 720, "3f474891c1a7f020be95c0d110480a65"],
        "test/files/webm/test-aac.webm" => [720, 405, "4ed098190fc04c63d4b3264ff049e731"],
        "test/files/webm/test-audio.webm" => [720, 405, "22945d987f0747213af1d445ed7d9d30"],
        "test/files/webm/test-av1.webm" => [720, 720, "3dce0abd35a4b2959eb161843f187c5a"],
        "test/files/webm/test-gbrp-vp9.webm" => [720, 720, "9e6dd357c758036cfd4e56a395aa359f"],
        "test/files/webm/test-hevc.webm" => [720, 720, "f13f08f28250f4d17dd1e89c4ffe598b"],
        "test/files/webm/test-silent-audio.webm" => [720, 720, "3f474891c1a7f020be95c0d110480a65"],
        "test/files/webm/test-yuv420p10le-vp9.webm" => [720, 480, "7b79d9c7e6770b6eeaaa8c6c309e17f9"],
      )
    end
  end

  context "Generating a video preview" do
    should "delete the temp file if ffmpeg fails" do
      file = MediaFile.open("test/files/webm/test-512x512.webm")
      FFmpeg.stubs(:shell!).raises(FFmpeg::Error)

      assert_raises(FFmpeg::Error) { FFmpeg.new(file).smart_video_preview! }
      assert_equal([], Dir.glob("#{Dir.tmpdir}/danbooru-video-preview-#{file.md5}-*"))
    end
  end

  context "Getting a video's streams" do
    should "not modify the video's metadata" do
      video = FFmpeg.new(MediaFile.open("test/files/webm/test-audio.webm"))
      streams = video.video_streams + video.audio_streams

      assert_equal(2, streams.size)
      assert(streams.all? { it[:packets].present? && it[:frames].present? })
      assert(video.metadata[:streams].none? { it.key?(:packets) || it.key?(:frames) })
    end

    should "only read the metadata that's used" do
      Danbooru::Tempfile.create(["danbooru-tagged-", ".webm"]) do |tagged|
        FFmpeg.shell!("ffmpeg -i test/files/webm/test-audio.webm -metadata comment=#{"a" * 100.kilobytes} -c copy -y #{tagged.path}", read: ["test/files/webm/test-audio.webm"], write: [tagged.path])
        video = FFmpeg.new(MediaFile.open(tagged.path))

        stub_const(FFmpeg, :METADATA_OUTPUT_LIMIT, 100.kilobytes) do
          assert_nil(video.metadata[:error])
          assert_nil(video.metadata.dig(:format, :tags, :comment))
          assert_equal(%w[best_effort_timestamp_time height media_type sample_aspect_ratio stream_index type width], video.video_stream[:frames].first.keys.sort)
        end
      end
    end

    should "only split the packets and frames by stream once" do
      video = FFmpeg.new(MediaFile.open("test/files/webm/test-audio.webm"))
      video.metadata[:packets_and_frames].expects(:select).twice.returns([])

      5.times { video.video_stream && video.audio_stream }
    end
  end

  context "a vp8 WebM file" do
    should "be parsed correctly" do
      file = MediaFile.open("test/files/webm/test-512x512.webm")

      assert_equal(512, file.width)
      assert_equal(512, file.height)
      assert_equal(12_345, file.file_size)
      assert_equal(:webm, file.file_ext)
      assert_equal("video/webm", file.mime_type)
      assert_equal("34dd2489f7aaa9e57eda1b996ff26ff7", file.md5)
      assert_equal("34dd2489f7aaa9e57eda1b996ff26ff7", file.pixel_hash)
      assert_equal(false, file.is_corrupt?)
      assert_equal(true, file.is_supported?)
      assert_equal(true, file.is_animated?)
      assert_equal(0.48, file.duration)
      assert_equal(10, file.frame_count)
      assert_equal(20.833333333333336, file.frame_rate)
      assert_equal({
        "File:FileType" => "WEBM",
        "Matroska:EBMLVersion" => 1,
        "Matroska:EBMLReadVersion" => 1,
        "Matroska:EBMLMaxIDLength" => 4,
        "Matroska:EBMLMaxSizeLength" => 8,
        "Matroska:DocType" => "webm",
        "Matroska:DocTypeVersion" => 2,
        "Matroska:DocTypeReadVersion" => 2,
        "Matroska:SeekID" => "0xc53bb6b (Cues)",
        "Matroska:SeekPosition" => 12_316,
        "Info:TimecodeScale" => "1 ms",
        "Info:MuxingApp" => "Lavf56.16.102",
        "Info:WritingApp" => "Lavf56.16.102",
        "Info:SegmentUID" => "6c3b10b9abab7bacb1f3289196185ac8",
        "Info:Duration" => "0.48 s",
        "Track1:TrackNumber" => 1,
        "Track1:TrackUID" => "01",
        "Track1:TrackLacing" => "No",
        "Track1:TrackLanguage" => "und",
        "Track1:CodecID" => "V_VP8",
        "Track1:TrackType" => "Video",
        "Track1:VideoFrameRate" => 50,
        "Track1:ImageWidth" => 512,
        "Track1:ImageHeight" => 512,
        "FFmpeg:PixFmt" => "yuv420p",
        "FFmpeg:FrameCount" => 10,
        "FFmpeg:VideoCodec" => "vp8",
        "FFmpeg:VideoProfile" => "0",
        "FFmpeg:VideoBitRate" => 196_650,
      }, file.metadata.to_h)
    end
  end

  context "a WebM file with a vp9 video track and an AAC audio track" do
    should "be parsed correctly" do
      file = MediaFile.open("test/files/webm/test-aac.webm")

      assert_equal(1280, file.width)
      assert_equal(720, file.height)
      assert_equal(58_943, file.file_size)
      assert_equal(:webm, file.file_ext)
      assert_equal("video/webm", file.mime_type)
      assert_equal("6f6bf9c91a81746558f79d7d767323cd", file.md5)
      assert_equal("6f6bf9c91a81746558f79d7d767323cd", file.pixel_hash)
      assert_equal(false, file.is_corrupt?)
      assert_equal(false, file.is_supported?)
      assert_equal(true, file.is_animated?)
      assert_equal(1.03, file.duration)
      assert_equal(10, file.frame_count)
      assert_equal(9.70873786407767, file.frame_rate)
      assert_equal({
        "File:FileType" => "WEBM",
        "Matroska:EBMLVersion" => 1,
        "Matroska:EBMLReadVersion" => 1,
        "Matroska:EBMLMaxIDLength" => 4,
        "Matroska:EBMLMaxSizeLength" => 8,
        "Matroska:DocType" => "webm",
        "Matroska:DocTypeVersion" => 2,
        "Matroska:DocTypeReadVersion" => 2,
        "Matroska:SeekID" => "0xc53bb6b (Cues)",
        "Matroska:SeekPosition" => 58_921,
        "Matroska:CompatibleBrands" => "mp42mp41iso4",
        "Matroska:MajorBrand" => "mp42",
        "Matroska:MinorVersion" => 0,
        "Info:TimecodeScale" => "1 ms",
        "Info:MuxingApp" => "Lavf",
        "Info:WritingApp" => "Lavf",
        "Info:Duration" => "1.03 s",
        "Track1:TrackNumber" => 1,
        "Track1:TrackUID" => "",
        "Track1:TrackLacing" => "No",
        "Track1:TrackLanguage" => "und",
        "Track1:CodecID" => "V_VP9",
        "Track1:TrackType" => "Video",
        "Track1:VideoFrameRate" => 10,
        "Track1:ImageWidth" => 1280,
        "Track1:ImageHeight" => 720,
        "Track1:VideoScanType" => "Progressive",
        "Track1:Matroska_0x15b0" => "U??\u0001U??\u0001U??\u0002",
        "Track2:TrackNumber" => 2,
        "Track2:TrackUID" => "",
        "Track2:TrackLacing" => "No",
        "Track2:TrackLanguage" => "und",
        "Track2:CodecID" => "A_AAC",
        "Track2:Matroska_0x16aa" => "\u0001E?U",
        "Track2:TrackType" => "Audio",
        "Track2:AudioChannels" => 2,
        "Track2:AudioSampleRate" => 48_000,
        "Track2:AudioBitsPerSample" => 32,
        "Track2:Encoder" => "Lavc libvpx-vp9",
        "Track2:HandlerName" => "Vireo Eyes v2.6.2",
        "Track2:VendorId" => "[0][0][0][0]",
        "Track2:Duration" => "00:00:01.000000000",
        "Track2:TagTrackUID" => "",
        "FFmpeg:PixFmt" => "yuv420p",
        "FFmpeg:FrameCount" => 10,
        "FFmpeg:VideoCodec" => "vp9",
        "FFmpeg:VideoProfile" => "Profile 0",
        "FFmpeg:VideoBitRate" => 420_924,
        "FFmpeg:AudioCodec" => "aac",
        "FFmpeg:AudioProfile" => "LC",
        "FFmpeg:AudioLayout" => "stereo",
        "FFmpeg:AudioBitRate" => 27_596,
        "FFmpeg:AudioPeakLoudness" => 0.1273503081016662,
        "FFmpeg:AudioAverageLoudness" => 0.018620871366628676,
        "FFmpeg:AudioLoudnessRange" => 0.0,
        "FFmpeg:AudioSilencePercentage" => 0.7360029126213592,
      }, file.metadata.to_h)
    end
  end

  context "a WebM file with a vp9 video track and an Opus audio track" do
    should "be parsed correctly" do
      file = MediaFile.open("test/files/webm/test-audio.webm")

      assert_equal(1280, file.width)
      assert_equal(720, file.height)
      assert_equal(62_428, file.file_size)
      assert_equal(:webm, file.file_ext)
      assert_equal("video/webm", file.mime_type)
      assert_equal("fb5e462a7fcf0331c2537ca74582bfce", file.md5)
      assert_equal("fb5e462a7fcf0331c2537ca74582bfce", file.pixel_hash)
      assert_equal(false, file.is_corrupt?)
      assert_equal(true, file.is_supported?)
      assert_equal(true, file.is_animated?)
      assert_equal(1.014, file.duration)
      assert_equal(10, file.frame_count)
      assert_equal(9.861932938856016, file.frame_rate)
      assert_equal({
        "File:FileType" => "WEBM",
        "Matroska:EBMLVersion" => 1,
        "Matroska:EBMLReadVersion" => 1,
        "Matroska:EBMLMaxIDLength" => 4,
        "Matroska:EBMLMaxSizeLength" => 8,
        "Matroska:DocType" => "webm",
        "Matroska:DocTypeVersion" => 4,
        "Matroska:DocTypeReadVersion" => 2,
        "Matroska:SeekID" => "0xc53bb6b (Cues)",
        "Matroska:SeekPosition" => 62_406,
        "Matroska:MajorBrand" => "mp42",
        "Matroska:MinorVersion" => 0,
        "Matroska:CompatibleBrands" => "mp42mp41iso4",
        "Matroska:Encoder" => "Lavf58.76.100",
        "Info:TimecodeScale" => "1 ms",
        "Info:MuxingApp" => "Lavf58.76.100",
        "Info:WritingApp" => "Lavf58.76.100",
        "Info:Duration" => "1.01 s",
        "Track1:TrackNumber" => 1,
        "Track1:TrackUID" => "e69cabe28b2eebe9",
        "Track1:TrackLacing" => "No",
        "Track1:TrackLanguage" => "und",
        "Track1:CodecID" => "V_VP9",
        "Track1:TrackType" => "Video",
        "Track1:VideoFrameRate" => 10,
        "Track1:ImageWidth" => 1280,
        "Track1:ImageHeight" => 720,
        "Track1:VideoScanType" => "Progressive",
        "Track1:Matroska_0x15b0" => "U??\u0001U??\u0002",
        "Track1:TagTrackUID" => "e69cabe28b2eebe9",
        "Track1:HandlerName" => "Vireo Eyes v2.6.2",
        "Track1:VendorId" => "[0][0][0][0]",
        "Track1:Encoder" => "Lavc58.134.100 libvpx-vp9",
        "Track1:Duration" => "00:00:01.007000000",
        "Track2:TrackNumber" => 2,
        "Track2:TrackUID" => "ea843da9bde1501d",
        "Track2:TrackLacing" => "No",
        "Track2:TrackLanguage" => "und",
        "Track2:CodecID" => "A_OPUS",
        "Track2:Matroska_0x16aa" => "c.?",
        "Track2:Matroska_0x16bb" => "\u0004Ĵ",
        "Track2:TrackType" => "Audio",
        "Track2:AudioChannels" => 2,
        "Track2:AudioSampleRate" => 48_000,
        "Track2:AudioBitsPerSample" => 32,
        "Track2:TagTrackUID" => "ea843da9bde1501d",
        "Track2:HandlerName" => "Vireo Ears v2.6.2",
        "Track2:VendorId" => "[0][0][0][0]",
        "Track2:Encoder" => "Lavc58.134.100 libopus",
        "Track2:Duration" => "00:00:01.010000000",
        "FFmpeg:PixFmt" => "yuv420p",
        "FFmpeg:FrameCount" => 10,
        "FFmpeg:VideoCodec" => "vp9",
        "FFmpeg:VideoProfile" => "Profile 0",
        "FFmpeg:VideoBitRate" => 430_840,
        "FFmpeg:AudioCodec" => "opus",
        "FFmpeg:AudioLayout" => "stereo",
        "FFmpeg:AudioBitRate" => 50_461,
        "FFmpeg:AudioPeakLoudness" => 0.1273503081016662,
        "FFmpeg:AudioAverageLoudness" => 0.018620871366628676,
        "FFmpeg:AudioLoudnessRange" => 0.0,
        "FFmpeg:AudioSilencePercentage" => 0.7476577909270218,
      }, file.metadata.to_h)
    end
  end

  context "an av1 WebM file" do
    should "be parsed correctly" do
      file = MediaFile.open("test/files/webm/test-av1.webm")

      assert_equal(512, file.width)
      assert_equal(512, file.height)
      assert_equal(4826, file.file_size)
      assert_equal(:webm, file.file_ext)
      assert_equal("video/webm", file.mime_type)
      assert_equal("41fd57d945e65457dc8b182c12262710", file.md5)
      assert_equal("41fd57d945e65457dc8b182c12262710", file.pixel_hash)
      assert_equal(false, file.is_corrupt?)
      assert_equal(true, file.is_supported?)
      assert_equal(true, file.is_animated?)
      assert_equal(0.48, file.duration)
      assert_equal(10, file.frame_count)
      assert_equal(20.833333333333336, file.frame_rate)
      assert_equal({
        "File:FileType" => "WEBM",
        "Matroska:EBMLVersion" => 1,
        "Matroska:EBMLReadVersion" => 1,
        "Matroska:EBMLMaxIDLength" => 4,
        "Matroska:EBMLMaxSizeLength" => 8,
        "Matroska:DocType" => "webm",
        "Matroska:DocTypeVersion" => 2,
        "Matroska:DocTypeReadVersion" => 2,
        "Matroska:SeekID" => "0xc53bb6b (Cues)",
        "Matroska:SeekPosition" => 4804,
        "Info:TimecodeScale" => "1 ms",
        "Info:MuxingApp" => "Lavf",
        "Info:WritingApp" => "Lavf",
        "Info:Duration" => "0.48 s",
        "Track1:TrackNumber" => 1,
        "Track1:TrackUID" => "",
        "Track1:TrackLacing" => "No",
        "Track1:TrackLanguage" => "und",
        "Track1:CodecID" => "V_AV1",
        "Track1:TrackType" => "Video",
        "Track1:VideoFrameRate" => 50,
        "Track1:ImageWidth" => 512,
        "Track1:ImageHeight" => 512,
        "Track1:VideoScanType" => "Progressive",
        "Track1:Matroska_0x15b0" => "U??\u0005U??\u0001",
        "Track1:TagTrackUID" => "",
        "Track1:Encoder" => "Lavc libaom-av1",
        "Track1:Duration" => "00:00:00.480000000",
        "FFmpeg:PixFmt" => "yuv420p",
        "FFmpeg:FrameCount" => 10,
        "FFmpeg:VideoCodec" => "av1",
        "FFmpeg:VideoProfile" => "Main",
        "FFmpeg:VideoBitRate" => 63_650,
      }, file.metadata.to_h)
    end
  end

  context "a vp9 WebM file with GBR pixel format" do
    should "be parsed correctly" do
      file = MediaFile.open("test/files/webm/test-gbrp-vp9.webm")

      assert_equal(512, file.width)
      assert_equal(512, file.height)
      assert_equal(14_795, file.file_size)
      assert_equal(:webm, file.file_ext)
      assert_equal("video/webm", file.mime_type)
      assert_equal("1bba50d6d331798c22c036b88b954748", file.md5)
      assert_equal("1bba50d6d331798c22c036b88b954748", file.pixel_hash)
      assert_equal(false, file.is_corrupt?)
      assert_equal(true, file.is_supported?)
      assert_equal(true, file.is_animated?)
      assert_equal(0.48, file.duration)
      assert_equal(10, file.frame_count)
      assert_equal(20.833333333333336, file.frame_rate)
      assert_equal({
        "File:FileType" => "WEBM",
        "Matroska:EBMLVersion" => 1,
        "Matroska:EBMLReadVersion" => 1,
        "Matroska:EBMLMaxIDLength" => 4,
        "Matroska:EBMLMaxSizeLength" => 8,
        "Matroska:DocType" => "webm",
        "Matroska:DocTypeVersion" => 2,
        "Matroska:DocTypeReadVersion" => 2,
        "Matroska:SeekID" => "0xc53bb6b (Cues)",
        "Matroska:SeekPosition" => 14_773,
        "Matroska:Encoder" => "Lavf58.76.100",
        "Info:TimecodeScale" => "1 ms",
        "Info:MuxingApp" => "Lavf58.76.100",
        "Info:WritingApp" => "Lavf58.76.100",
        "Info:Duration" => "0.48 s",
        "Track1:TrackNumber" => 1,
        "Track1:TrackUID" => "14fa6ebe3d63c583",
        "Track1:TrackLacing" => "No",
        "Track1:TrackLanguage" => "und",
        "Track1:CodecID" => "V_VP9",
        "Track1:TrackType" => "Video",
        "Track1:VideoFrameRate" => 50,
        "Track1:ImageWidth" => 512,
        "Track1:ImageHeight" => 512,
        "Track1:VideoScanType" => "Progressive",
        "Track1:Matroska_0x15b0" => "U??U??\u0002",
        "Track1:TagTrackUID" => "14fa6ebe3d63c583",
        "Track1:Encoder" => "Lavc58.134.100 libvpx-vp9",
        "Track1:Duration" => "00:00:00.480000000",
        "FFmpeg:PixFmt" => "gbrp",
        "FFmpeg:FrameCount" => 10,
        "FFmpeg:VideoCodec" => "vp9",
        "FFmpeg:VideoProfile" => "Profile 1",
        "FFmpeg:VideoBitRate" => 236_350,
      }, file.metadata.to_h)
    end
  end

  context "an h265/HEVC WebM file" do
    should "be parsed correctly" do
      file = MediaFile.open("test/files/webm/test-hevc.webm")

      assert_equal(512, file.width)
      assert_equal(512, file.height)
      assert_equal(8686, file.file_size)
      assert_equal(:webm, file.file_ext)
      assert_equal("video/webm", file.mime_type)
      assert_equal("b9e1352a07667d546d14f6f85db6601e", file.md5)
      assert_equal("b9e1352a07667d546d14f6f85db6601e", file.pixel_hash)
      assert_equal(false, file.is_corrupt?)
      assert_equal(false, file.is_supported?)
      assert_equal(true, file.is_animated?)
      assert_equal(0.48, file.duration)
      assert_equal(10, file.frame_count)
      assert_equal(20.833333333333336, file.frame_rate)
      assert_equal({
        "File:FileType" => "WEBM",
        "Matroska:EBMLVersion" => 1,
        "Matroska:EBMLReadVersion" => 1,
        "Matroska:EBMLMaxIDLength" => 4,
        "Matroska:EBMLMaxSizeLength" => 8,
        "Matroska:DocType" => "webm",
        "Matroska:DocTypeVersion" => 2,
        "Matroska:DocTypeReadVersion" => 2,
        "Matroska:SeekID" => "0xc53bb6b (Cues)",
        "Matroska:SeekPosition" => 8664,
        "Info:TimecodeScale" => "1 ms",
        "Info:MuxingApp" => "Lavf",
        "Info:WritingApp" => "Lavf",
        "Info:Duration" => "0.48 s",
        "Track1:TrackNumber" => 1,
        "Track1:TrackUID" => "",
        "Track1:TrackLacing" => "No",
        "Track1:TrackLanguage" => "und",
        "Track1:CodecID" => "V_MPEGH/ISO/HEVC",
        "Track1:TrackType" => "Video",
        "Track1:VideoFrameRate" => 50,
        "Track1:ImageWidth" => 512,
        "Track1:ImageHeight" => 512,
        "Track1:VideoScanType" => "Progressive",
        "Track1:Matroska_0x15b0" => "U??\u0005U??\u0001",
        "Track1:TagTrackUID" => "",
        "Track1:Encoder" => "Lavc libx265",
        "Track1:Duration" => "00:00:00.480000000",
        "FFmpeg:PixFmt" => "yuv420p",
        "FFmpeg:FrameCount" => 10,
        "FFmpeg:VideoCodec" => "hevc",
        "FFmpeg:VideoProfile" => "Main",
        "FFmpeg:VideoBitRate" => 95_800,
      }, file.metadata.to_h)
    end
  end

  context "a WebM file with a silent Opus audio track" do
    should "be parsed correctly" do
      file = MediaFile.open("test/files/webm/test-silent-audio.webm")

      assert_equal(512, file.width)
      assert_equal(512, file.height)
      assert_equal(12_786, file.file_size)
      assert_equal(:webm, file.file_ext)
      assert_equal("video/webm", file.mime_type)
      assert_equal("0f97e9a5f9493ac52aad4eee1ba28d8c", file.md5)
      assert_equal("0f97e9a5f9493ac52aad4eee1ba28d8c", file.pixel_hash)
      assert_equal(false, file.is_corrupt?)
      assert_equal(true, file.is_supported?)
      assert_equal(true, file.is_animated?)
      assert_equal(0.501, file.duration)
      assert_equal(10, file.frame_count)
      assert_equal(19.960079840319363, file.frame_rate)
      assert_equal({
        "File:FileType" => "WEBM",
        "Matroska:EBMLVersion" => 1,
        "Matroska:EBMLReadVersion" => 1,
        "Matroska:EBMLMaxIDLength" => 4,
        "Matroska:EBMLMaxSizeLength" => 8,
        "Matroska:DocType" => "webm",
        "Matroska:DocTypeVersion" => 4,
        "Matroska:DocTypeReadVersion" => 2,
        "Matroska:SeekID" => "0xc53bb6b (Cues)",
        "Matroska:SeekPosition" => 12_764,
        "Matroska:Encoder" => "Lavf58.76.100",
        "Info:TimecodeScale" => "1 ms",
        "Info:MuxingApp" => "Lavf58.76.100",
        "Info:WritingApp" => "Lavf58.76.100",
        "Info:Duration" => "0.50 s",
        "Track1:TrackNumber" => 1,
        "Track1:TrackUID" => "4efd50a222543e15",
        "Track1:TrackLacing" => "No",
        "Track1:TrackLanguage" => "und",
        "Track1:CodecID" => "V_VP8",
        "Track1:TrackType" => "Video",
        "Track1:VideoFrameRate" => 50,
        "Track1:ImageWidth" => 512,
        "Track1:ImageHeight" => 512,
        "Track1:VideoScanType" => "Progressive",
        "Track1:TagTrackUID" => "4efd50a222543e15",
        "Track1:Duration" => "00:00:00.487000000",
        "Track2:TrackNumber" => 2,
        "Track2:TrackUID" => "fdb73abc369ba046",
        "Track2:TrackLacing" => "No",
        "Track2:TrackLanguage" => "und",
        "Track2:CodecID" => "A_OPUS",
        "Track2:Matroska_0x16aa" => "c.?",
        "Track2:Matroska_0x16bb" => "\u0004Ĵ",
        "Track2:TrackType" => "Audio",
        "Track2:AudioChannels" => 2,
        "Track2:AudioSampleRate" => 48_000,
        "Track2:AudioBitsPerSample" => 16,
        "Track2:TagTrackUID" => "fdb73abc369ba046",
        "Track2:Encoder" => "Lavc58.134.100 libopus",
        "Track2:Duration" => "00:00:00.501000000",
        "FFmpeg:PixFmt" => "yuv420p",
        "FFmpeg:FrameCount" => 10,
        "FFmpeg:VideoCodec" => "vp8",
        "FFmpeg:VideoProfile" => "0",
        "FFmpeg:VideoBitRate" => 188_407,
        "FFmpeg:AudioCodec" => "opus",
        "FFmpeg:AudioLayout" => "stereo",
        "FFmpeg:AudioBitRate" => 1197,
        "FFmpeg:AudioPeakLoudness" => 1.0e-50,
        "FFmpeg:AudioAverageLoudness" => 0.00031622776601683794,
        "FFmpeg:AudioLoudnessRange" => 0.0,
        "FFmpeg:AudioSilencePercentage" => 0.9850299401197604,
      }, file.metadata.to_h)
    end
  end

  context "a 10-bit vp9 WebM file" do
    should "be parsed correctly" do
      file = MediaFile.open("test/files/webm/test-yuv420p10le-vp9.webm")

      assert_equal(720, file.width)
      assert_equal(480, file.height)
      assert_equal(7215, file.file_size)
      assert_equal(:webm, file.file_ext)
      assert_equal("video/webm", file.mime_type)
      assert_equal("a5674fdb66d86f1bed8470fc32b8c590", file.md5)
      assert_equal("a5674fdb66d86f1bed8470fc32b8c590", file.pixel_hash)
      assert_equal(false, file.is_corrupt?)
      assert_equal(false, file.is_supported?)
      assert_equal(true, file.is_animated?)
      assert_equal(10.0, file.duration)
      assert_equal(50, file.frame_count)
      assert_equal(5.0, file.frame_rate)
      assert_equal({
        "File:FileType" => "WEBM",
        "Matroska:EBMLVersion" => 1,
        "Matroska:EBMLReadVersion" => 1,
        "Matroska:EBMLMaxIDLength" => 4,
        "Matroska:EBMLMaxSizeLength" => 8,
        "Matroska:DocType" => "webm",
        "Matroska:DocTypeVersion" => 2,
        "Matroska:DocTypeReadVersion" => 2,
        "Matroska:SeekID" => "0xc53bb6b (Cues)",
        "Matroska:SeekPosition" => 7193,
        "Matroska:MajorBrand" => "isom",
        "Matroska:MinorVersion" => 512,
        "Matroska:CompatibleBrands" => "isomiso2mp41",
        "Matroska:Encoder" => "Lavf58.76.100",
        "Info:TimecodeScale" => "1 ms",
        "Info:MuxingApp" => "Lavf58.76.100",
        "Info:WritingApp" => "Lavf58.76.100",
        "Info:Duration" => "10.00 s",
        "Track1:TrackNumber" => 1,
        "Track1:TrackUID" => "7e18800b4ded454b",
        "Track1:TrackLacing" => "No",
        "Track1:TrackLanguage" => "und",
        "Track1:CodecID" => "V_VP9",
        "Track1:TrackType" => "Video",
        "Track1:VideoFrameRate" => 5,
        "Track1:ImageWidth" => 720,
        "Track1:ImageHeight" => 480,
        "Track1:VideoScanType" => "Progressive",
        "Track1:Matroska_0x15b0" => "U??\u0002U??\u0001U??\u0002",
        "Track1:TagTrackUID" => "7e18800b4ded454b",
        "Track1:HandlerName" => "VideoHandler",
        "Track1:VendorId" => "[0][0][0][0]",
        "Track1:Encoder" => "Lavc58.134.100 libvpx-vp9",
        "Track1:Duration" => "00:00:10.000000000",
        "FFmpeg:PixFmt" => "yuv420p10le",
        "FFmpeg:FrameCount" => 50,
        "FFmpeg:VideoCodec" => "vp9",
        "FFmpeg:VideoProfile" => "Profile 2",
        "FFmpeg:VideoBitRate" => 4935,
      }, file.metadata.to_h)
    end
  end

  context "a WebM file with fake dimensions in the container metadata" do
    # A copy of test-512x512.webm with the dimensions changed to 16x16 with `mkvpropedit --edit track:v1 --set pixel-width=16 --set pixel-height=16`.
    should "not be supported" do
      file = MediaFile.open("test/files/webm/test-512x512-fake-dimensions.webm")

      assert_equal("afc0311c78858332e733053f8b51cff9", file.md5)
      assert_equal("afc0311c78858332e733053f8b51cff9", file.pixel_hash)
      assert_equal([512, 512], file.dimensions)
      assert_equal(false, file.is_supported?)
    end

    # A 16x16 1-frame VP9 video with pixel-width=8, pixel-height=8, display-width=16, display-height=16.
    should "not be supported even when DisplayWidth and DisplayHeight match the decoded frames" do
      file = MediaFile.open("test/files/webm/test-16x16-fake-dimensions.webm")

      assert_equal("0ffe2540b8faa9ff2201ffa44a897ae8", file.md5)
      assert_equal("0ffe2540b8faa9ff2201ffa44a897ae8", file.pixel_hash)
      assert_equal([16, 16], file.dimensions)
      assert_equal([16, 16], file.raw_dimensions)
      assert_equal(false, file.is_supported?)
    end
  end

  context "a WebM file with an extreme pixel aspect ratio" do
    # A 16x16 1-frame VP9 video with `-aspect 10:1`.
    should "not be supported when stretched beyond 4:1" do
      file = MediaFile.open("test/files/webm/test-16x16-extreme-aspect.webm")

      assert_equal("926153bd0510187ea0a9be215a43abe3", file.md5)
      assert_equal("926153bd0510187ea0a9be215a43abe3", file.pixel_hash)
      assert_equal([160, 16], file.dimensions)
      assert_equal([16, 16], file.raw_dimensions)
      assert_equal(false, file.is_supported?)
    end

    # A 16x16 1-frame VP9 video with `-aspect 1:5`.
    should "not be supported when squished below 1:4" do
      file = MediaFile.open("test/files/webm/test-16x16-squished-aspect.webm")

      assert_equal("ede61f597cbeb658271bc8da4e3cdf0d", file.md5)
      assert_equal("ede61f597cbeb658271bc8da4e3cdf0d", file.pixel_hash)
      assert_equal([3, 16], file.dimensions)
      assert_equal([16, 16], file.raw_dimensions)
      assert_equal(false, file.is_supported?)
    end
  end

  context "a WebM file with a non-pixel DisplayUnit" do
    # A 16x16 1-frame VP9 video with display-unit=3 (Display Aspect Ratio), display-width=16, display-height=9.
    should "be supported" do
      file = MediaFile.open("test/files/webm/test-16x16-display-unit.webm")

      assert_equal("33b9f0aa2a1efa1b23d50fe869867fd9", file.md5)
      assert_equal("33b9f0aa2a1efa1b23d50fe869867fd9", file.pixel_hash)
      assert_equal([28, 16], file.dimensions)
      assert_equal([16, 16], file.raw_dimensions)
      assert_equal(true, file.is_supported?)
    end
  end

  context "an anamorphic WebM file with non-square pixels" do
    # A copy of test-av1.webm with a 2:1 display aspect ratio (`ffmpeg -i test-av1.webm -an -c:v copy -aspect 2:1`).
    should "be parsed correctly" do
      file = MediaFile.open("test/files/webm/test-512x512-anamorphic.webm")

      # The video is coded at 512x512 with a 2:1 pixel aspect ratio, so it should display at 1024x512, not 512x512
      assert_equal(1024, file.width)
      assert_equal(512, file.height)
      assert_equal(4426, file.file_size)
      assert_equal(:webm, file.file_ext)
      assert_equal("video/webm", file.mime_type)
      assert_equal("bd86336b9233d0b760b186edbb115a65", file.md5)
      assert_equal("bd86336b9233d0b760b186edbb115a65", file.pixel_hash)
      assert_equal(false, file.is_corrupt?)
      assert_equal(true, file.is_supported?)
      assert_equal(true, file.is_animated?)
      assert_equal(0.48, file.duration)
      assert_equal(10, file.frame_count)
      assert_equal(20.833333333333336, file.frame_rate)
      assert_equal({
        "File:FileType" => "WEBM",
        "Matroska:EBMLVersion" => 1,
        "Matroska:EBMLReadVersion" => 1,
        "Matroska:EBMLMaxIDLength" => 4,
        "Matroska:EBMLMaxSizeLength" => 8,
        "Matroska:DocType" => "webm",
        "Matroska:DocTypeVersion" => 2,
        "Matroska:DocTypeReadVersion" => 2,
        "Matroska:SeekID" => "0xc53bb6b (Cues)",
        "Matroska:SeekPosition" => 4404,
        "Matroska:Encoder" => "Lavf63.1.102",
        "Info:TimecodeScale" => "1 ms",
        "Info:MuxingApp" => "Lavf63.1.102",
        "Info:WritingApp" => "Lavf63.1.102",
        "Info:Duration" => "0.48 s",
        "Track1:TrackNumber" => 1,
        "Track1:TrackUID" => "c9fa2ee29078bcbc",
        "Track1:TrackLacing" => "No",
        "Track1:TrackLanguage" => "und",
        "Track1:CodecID" => "V_AV1",
        "Track1:TrackType" => "Video",
        "Track1:VideoFrameRate" => 50,
        "Track1:ImageWidth" => 512,
        "Track1:ImageHeight" => 512,
        "Track1:VideoScanType" => "Progressive",
        "Track1:DisplayWidth" => 1024,
        "Track1:DisplayHeight" => 512,
        "Track1:Matroska_0x15b0" => "U??\u0005U??\u0001",
        "Track1:MaxBlockAdditionID" => 0,
        "Track1:TagTrackUID" => "c9fa2ee29078bcbc",
        "Track1:Encoder" => "Lavc libaom-av1",
        "Track1:Duration" => "00:00:00.480000000",
        "FFmpeg:PixFmt" => "yuv420p",
        "FFmpeg:FrameCount" => 10,
        "FFmpeg:VideoCodec" => "av1",
        "FFmpeg:VideoProfile" => "Main",
        "FFmpeg:VideoBitRate" => 63_650,
      }, file.metadata.to_h)
    end
  end

  context "a WebM file with a fake duration in the container metadata" do
    # A 141 second 16x16 VP9 video (`ffmpeg -f lavfi -i color=c=black:s=16x16:r=1 -t 141 -pix_fmt yuv420p -c:v libvpx-vp9`)
    # with the Matroska Duration element (the 8-byte float after the 0x4489 element ID) changed to 1 second.
    should "read the real duration from the packets" do
      file = MediaFile.open("test/files/webm/test-16x16-fake-duration.webm")

      assert_equal("b089d855caa755f3cd3d13f453d6645d", file.md5)
      assert_equal("b089d855caa755f3cd3d13f453d6645d", file.pixel_hash)
      assert_equal(1.0, FFmpeg.new(file).container_duration)
      assert_equal(141.0, file.duration)
      assert_equal(true, file.is_supported?)
      assert_equal(false, file.is_corrupt?)
    end
  end

  context "a WebM file with a single 141 second frame and a fake duration in the container metadata" do
    # A single VP9 frame lasting 141 seconds, with the Matroska Duration element set to 1 second.
    should "read the real duration from the packets" do
      file = MediaFile.open("test/files/webm/test-16x16-one-frame-fake-duration.webm")

      assert_equal("ec4fe8eb29fae4d94278082704f149a0", file.md5)
      assert_equal("ec4fe8eb29fae4d94278082704f149a0", file.pixel_hash)
      assert_equal(1.0, FFmpeg.new(file).container_duration)
      assert_equal(141.0, file.duration)
      assert_equal(1, file.frame_count)
      assert_equal(false, file.is_corrupt?)
    end
  end

  context "a WebM truncated before its first frame" do
    should "be corrupt" do
      webm = File.binread("test/files/webm/test-512x512.webm")

      with_media_file(webm[0, webm.bytesize / 2]) do |file|
        assert_equal(0, file.width)
        assert_equal(0, file.height)
        assert_equal(6172, file.file_size)
        assert_equal(:webm, file.file_ext)
        assert_equal("video/webm", file.mime_type)
        assert_equal("285b78e6afcda01aacfb4753372c1796", file.md5)
        assert_equal("285b78e6afcda01aacfb4753372c1796", file.pixel_hash)
        assert_equal(true, file.is_corrupt?)
        assert_equal(true, file.is_supported?)
        assert_equal(true, file.is_animated?)
        assert_equal(0.48, file.duration)
        assert_equal(0, file.frame_count)
        assert_equal(0.0, file.frame_rate)
        assert_equal({
          "File:FileType" => "WEBM",
          "Matroska:EBMLVersion" => 1,
          "Matroska:EBMLReadVersion" => 1,
          "Matroska:EBMLMaxIDLength" => 4,
          "Matroska:EBMLMaxSizeLength" => 8,
          "Matroska:DocType" => "webm",
          "Matroska:DocTypeVersion" => 2,
          "Matroska:DocTypeReadVersion" => 2,
          "Matroska:SeekID" => "0xc53bb6b (Cues)",
          "Matroska:SeekPosition" => 12_316,
          "Info:TimecodeScale" => "1 ms",
          "Info:MuxingApp" => "Lavf56.16.102",
          "Info:WritingApp" => "Lavf56.16.102",
          "Info:SegmentUID" => "6c3b10b9abab7bacb1f3289196185ac8",
          "Info:Duration" => "0.48 s",
          "Track1:TrackNumber" => 1,
          "Track1:TrackUID" => "01",
          "Track1:TrackLacing" => "No",
          "Track1:TrackLanguage" => "und",
          "Track1:CodecID" => "V_VP8",
          "Track1:TrackType" => "Video",
          "Track1:VideoFrameRate" => 50,
          "Track1:ImageWidth" => 512,
          "Track1:ImageHeight" => 512,
          "FFmpeg:Error" => "ffmpeg failed: [in#0/matroska,webm @ 0xADDRESS] File ended prematurely",
          "FFmpeg:PixFmt" => "yuv420p",
          "FFmpeg:FrameCount" => 0,
          "FFmpeg:VideoCodec" => "vp8",
        }, file.metadata.to_h.merge("FFmpeg:Error" => file.metadata["FFmpeg:Error"].gsub(/0x[0-9a-f]+/, "0xADDRESS")))

        error = assert_raises(MediaAsset::Error) { MediaAsset.validate_media_file!(file, create(:user)) }
        assert_equal("File is corrupt", error.message)
      end
    end
  end

  context "a WebM truncated after its first frame" do
    should "be corrupt" do
      webm = File.binread("test/files/webm/test-512x512.webm")

      with_media_file(webm[0, webm.bytesize * 9 / 10]) do |file|
        assert_equal(512, file.width)
        assert_equal(512, file.height)
        assert_equal(11_110, file.file_size)
        assert_equal(:webm, file.file_ext)
        assert_equal("video/webm", file.mime_type)
        assert_equal("626ab3f89e533d796506e400e1ced7af", file.md5)
        assert_equal("626ab3f89e533d796506e400e1ced7af", file.pixel_hash)
        assert_equal(true, file.is_corrupt?)
        assert_equal(true, file.is_supported?)
        assert_equal(true, file.is_animated?)
        assert_equal(0.48, file.duration)
        assert_equal(7, file.frame_count)
        assert_equal(14.583333333333334, file.frame_rate)
        assert_equal({
          "File:FileType" => "WEBM",
          "Matroska:EBMLVersion" => 1,
          "Matroska:EBMLReadVersion" => 1,
          "Matroska:EBMLMaxIDLength" => 4,
          "Matroska:EBMLMaxSizeLength" => 8,
          "Matroska:DocType" => "webm",
          "Matroska:DocTypeVersion" => 2,
          "Matroska:DocTypeReadVersion" => 2,
          "Matroska:SeekID" => "0xc53bb6b (Cues)",
          "Matroska:SeekPosition" => 12_316,
          "Info:TimecodeScale" => "1 ms",
          "Info:MuxingApp" => "Lavf56.16.102",
          "Info:WritingApp" => "Lavf56.16.102",
          "Info:SegmentUID" => "6c3b10b9abab7bacb1f3289196185ac8",
          "Info:Duration" => "0.48 s",
          "Track1:TrackNumber" => 1,
          "Track1:TrackUID" => "01",
          "Track1:TrackLacing" => "No",
          "Track1:TrackLanguage" => "und",
          "Track1:CodecID" => "V_VP8",
          "Track1:TrackType" => "Video",
          "Track1:VideoFrameRate" => 50,
          "Track1:ImageWidth" => 512,
          "Track1:ImageHeight" => 512,
          "FFmpeg:Error" => "ffmpeg failed: [in#0/matroska,webm @ 0xADDRESS] File ended prematurely",
          "FFmpeg:PixFmt" => "yuv420p",
          "FFmpeg:FrameCount" => 7,
          "FFmpeg:VideoCodec" => "vp8",
          "FFmpeg:VideoProfile" => "0",
          "FFmpeg:VideoBitRate" => 176_366,
        }, file.metadata.to_h.merge("FFmpeg:Error" => file.metadata["FFmpeg:Error"].gsub(/0x[0-9a-f]+/, "0xADDRESS")))

        assert_match(/File ended prematurely/, file.error)
      end
    end
  end

  # Like WebMs recorded in browsers with MediaRecorder, which are written as they're recorded.
  context "a WebM with an unknown segment size and no cues" do
    should "be parsed correctly" do
      MediaFile.open("test/files/webm/test-512x512-unknown-size.webm") do |file|
        assert_equal(512, file.width)
        assert_equal(512, file.height)
        assert_equal(12_240, file.file_size)
        assert_equal(:webm, file.file_ext)
        assert_equal("video/webm", file.mime_type)
        assert_equal("fa68117da870bf8145e2dd690c5e7e89", file.md5)
        assert_equal("fa68117da870bf8145e2dd690c5e7e89", file.pixel_hash)
        assert_equal(false, file.is_corrupt?)
        assert_equal(true, file.is_supported?)
        assert_equal(true, file.is_animated?)
        assert_equal(0.48, file.duration)
        assert_equal(10, file.frame_count)
        assert_equal(20.833333333333336, file.frame_rate)
        assert_equal({
          "File:FileType" => "WEBM",
          "Matroska:EBMLVersion" => 1,
          "Matroska:EBMLReadVersion" => 1,
          "Matroska:EBMLMaxIDLength" => 4,
          "Matroska:EBMLMaxSizeLength" => 8,
          "Matroska:DocType" => "webm",
          "Matroska:DocTypeVersion" => 2,
          "Matroska:DocTypeReadVersion" => 2,
          "Matroska:SeekID" => "0x254c367 (Tags)",
          "Matroska:SeekPosition" => 322,
          "Matroska:Encoder" => "Lavf63.16.100",
          "Info:TimecodeScale" => "1 ms",
          "Info:MuxingApp" => "Lavf63.16.100",
          "Info:WritingApp" => "Lavf63.16.100",
          "Track1:TrackNumber" => 1,
          "Track1:TrackUID" => "bba68904c3cdd028",
          "Track1:TrackLacing" => "No",
          "Track1:TrackLanguage" => "und",
          "Track1:CodecID" => "V_VP8",
          "Track1:TrackType" => "Video",
          "Track1:VideoFrameRate" => 50,
          "Track1:ImageWidth" => 512,
          "Track1:ImageHeight" => 512,
          "Track1:VideoScanType" => "Progressive",
          "FFmpeg:PixFmt" => "yuv420p",
          "FFmpeg:FrameCount" => 10,
          "FFmpeg:VideoCodec" => "vp8",
          "FFmpeg:VideoProfile" => "0",
          "FFmpeg:VideoBitRate" => 196_650,
        }, file.metadata.to_h)
      end
    end

    should "be corrupt if it's missing part of its last frame" do
      webm = File.binread("test/files/webm/test-512x512-unknown-size.webm")

      with_media_file(webm[0...-5]) do |file|
        assert_equal(512, file.width)
        assert_equal(512, file.height)
        assert_equal(12_235, file.file_size)
        assert_equal(:webm, file.file_ext)
        assert_equal("video/webm", file.mime_type)
        assert_equal("d4ad44573564d1930673259af6190edc", file.md5)
        assert_equal("d4ad44573564d1930673259af6190edc", file.pixel_hash)
        assert_equal(true, file.is_corrupt?)
        assert_equal(true, file.is_supported?)
        assert_equal(true, file.is_animated?)
        assert_nil(file.duration)
        assert_equal(9, file.frame_count)
        assert_nil(file.frame_rate)
        assert_equal({
          "File:FileType" => "WEBM",
          "Matroska:EBMLVersion" => 1,
          "Matroska:EBMLReadVersion" => 1,
          "Matroska:EBMLMaxIDLength" => 4,
          "Matroska:EBMLMaxSizeLength" => 8,
          "Matroska:DocType" => "webm",
          "Matroska:DocTypeVersion" => 2,
          "Matroska:DocTypeReadVersion" => 2,
          "Matroska:SeekID" => "0x254c367 (Tags)",
          "Matroska:SeekPosition" => 322,
          "Matroska:Encoder" => "Lavf63.16.100",
          "Info:TimecodeScale" => "1 ms",
          "Info:MuxingApp" => "Lavf63.16.100",
          "Info:WritingApp" => "Lavf63.16.100",
          "Track1:TrackNumber" => 1,
          "Track1:TrackUID" => "bba68904c3cdd028",
          "Track1:TrackLacing" => "No",
          "Track1:TrackLanguage" => "und",
          "Track1:CodecID" => "V_VP8",
          "Track1:TrackType" => "Video",
          "Track1:VideoFrameRate" => 50,
          "Track1:ImageWidth" => 512,
          "Track1:ImageHeight" => 512,
          "Track1:VideoScanType" => "Progressive",
          "FFmpeg:Error" => "ffmpeg failed: [in#0/matroska,webm @ 0xADDRESS] File ended prematurely",
          "FFmpeg:PixFmt" => "yuv420p",
          "FFmpeg:FrameCount" => 9,
          "FFmpeg:VideoCodec" => "vp8",
          "FFmpeg:VideoProfile" => "0",
        }, file.metadata.to_h.merge("FFmpeg:Error" => file.metadata["FFmpeg:Error"].gsub(/0x[0-9a-f]+/, "0xADDRESS")))

        assert_match(/File ended prematurely/, file.error)
      end
    end
  end

  context "a WebM file with Vorbis audio" do
    should "be supported" do
      file = MediaFile.open("test/files/webm/test-16x16-vorbis.webm")

      assert_equal(:webm, file.file_ext)
      assert_equal("vorbis", file.audio_codec)
      assert_equal(false, file.is_corrupt?)
      assert_equal(true, file.is_supported?)
    end
  end

  context "a WebM file with more than one audio track" do
    should "not be supported" do
      file = MediaFile.open("test/files/webm/test-16x16-two-audio-tracks.webm")

      assert_equal("opus", file.audio_codec)
      assert_equal(false, file.is_corrupt?)
      assert_equal(false, file.is_supported?)
    end
  end

  context "a WebM file whose audio track comes before its video track" do
    should "be supported" do
      file = MediaFile.open("test/files/webm/test-16x16-audio-first.webm")

      assert_equal("Audio", file.metadata["Track1:TrackType"])
      assert_equal([16, 16], file.dimensions)
      assert_equal(true, file.is_supported?)
    end
  end

  context "a Matroska file with a .webm extension" do
    should "not be supported" do
      file = MediaFile.open("test/files/webm/test-16x16-matroska.webm")

      assert_equal("matroska", file.metadata["Matroska:DocType"])
      assert_equal("vp8", file.video_codec)
      assert_equal(false, file.is_supported?)
    end
  end
end
