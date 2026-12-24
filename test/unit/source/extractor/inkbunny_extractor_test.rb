require "test_helper"

module Source::Tests::Extractor
  class InkbunnyExtractorTest < ActiveSupport::ExtractorTestCase
    setup { skip "Inkbunny credentials not configured" unless Source::Extractor::Inkbunny.enabled? }

    context "A submission url" do
      strategy_should_work(
        "https://inkbunny.net/s/2973731-p2-#pictop",
        page_url: "https://inkbunny.net/s/2973731",
        image_urls: [
          %r{https://\w+.ib.metapix.net/files/full/4441/4441953_Yupa_25-1.jpg},
          %r{https://\w+.ib.metapix.net/files/full/4441/4441954_Yupa_25-2.jpg},
          %r{https://\w+.ib.metapix.net/files/full/4441/4441955_Yupa_25-3.jpg},
        ],
        media_files: [
          { file_size: 500_463 },
          { file_size: 506_992 },
          { file_size: 509_096 },
        ],
        profile_url: "https://inkbunny.net/Yupa",
        profile_urls: [
          "https://inkbunny.net/Yupa",
          "https://inkbunny.net/user.php?user_id=483689",
        ],
        display_name: nil,
        artist_name: "Yupa",
        published_at: nil,
        updated_at: nil,
        tag_name: "yupa",
        tags: ["cub", "cum", "cum in pussy", "cum inside", "cumming", "disembodied penis", "female", "fox", "furry", "girl", "kemololi", "loli", "nude", "pussy", "underwear"],
        dtext_artist_commentary_desc: <<~EOS.chomp,
          commission work for "shadowkami":[https://inkbunny.net/shadowkami]

          Thank you!
        EOS
      )
    end

    context "A direct image url" do
      strategy_should_work(
        "https://tx.ib.metapix.net/files/full/4441/4441954_Yupa_25-2.jpg",
        image_urls: %w[https://tx.ib.metapix.net/files/full/4441/4441954_Yupa_25-2.jpg],
        media_files: [{ file_size: 506_992 }],
        page_url: nil,
        display_name: nil,
        published_at: nil,
        updated_at: nil,
      )
    end

    context "A stale session ID should automatically refresh the session ID" do
      setup do
        Cache.put("inkbunny-session-id", "invalid", 1.hour)
      end

      strategy_should_work(
        "https://inkbunny.net/s/2973731-p2-#pictop",
        page_url: "https://inkbunny.net/s/2973731",
        image_urls: [
          %r{https://\w+.ib.metapix.net/files/full/4441/4441953_Yupa_25-1.jpg},
          %r{https://\w+.ib.metapix.net/files/full/4441/4441954_Yupa_25-2.jpg},
          %r{https://\w+.ib.metapix.net/files/full/4441/4441955_Yupa_25-3.jpg},
        ],
        profile_url: "https://inkbunny.net/Yupa",
        profile_urls: %w[https://inkbunny.net/Yupa https://inkbunny.net/user.php?user_id=483689],
        display_name: nil,
        artist_name: "Yupa",
        published_at: nil,
        updated_at: nil,
        tags: [
          "cub",
          "cum",
          "cum in pussy",
          "cum inside",
          "cumming",
          "disembodied penis",
          "female",
          "fox",
          "furry",
          "girl",
          "kemololi",
          "loli",
          "nude",
          "pussy",
          "underwear",
        ],
        dtext_artist_commentary_desc: <<~EOS.chomp,
          commission work for "shadowkami":[https://inkbunny.net/shadowkami]

          Thank you!
        EOS
      )
    end
  end
end
