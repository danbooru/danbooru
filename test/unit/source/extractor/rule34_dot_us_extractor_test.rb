require "test_helper"

module Source::Tests::Extractor
  class Rule34DotUsExtractorTest < ActiveSupport::ExtractorTestCase
    context "A https://rule34.us/index.php?r=posts/view&id=$post_id URL" do
      strategy_should_work(
        "https://rule34.us/index.php?r=posts/view&id=6204967",
        page_url: "https://rule34.us/index.php?r=posts/view&id=6204967",
        profile_url: nil,
        profile_urls: [],
        display_name: nil,
        username: nil,
        published_at: nil,
        updated_at: nil,
        image_urls: ["https://img2.rule34.us/images/23/66/236690fd962fa394edf9894450261dac.png"],
        tags: %w[sora kingdom_hearts rule_63 ai_generated brown_hair female genderswap_(mtf) nai_diffusion stable_diffusion],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "",
        media_files: [{ file_size: 503_358 }],
      )
    end

    context "A https://rule34.us/hotlink.php?hash=$md5 URL" do
      strategy_should_work(
        "https://rule34.us/hotlink.php?hash=236690fd962fa394edf9894450261dac",
        page_url: "https://rule34.us/index.php?r=posts/view&id=6204967",
        profile_url: nil,
        profile_urls: [],
        display_name: nil,
        username: nil,
        published_at: nil,
        updated_at: nil,
        image_urls: ["https://img2.rule34.us/images/23/66/236690fd962fa394edf9894450261dac.png"],
        tags: %w[sora kingdom_hearts rule_63 ai_generated brown_hair female genderswap_(mtf) nai_diffusion stable_diffusion],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "",
        media_files: [{ file_size: 503_358 }],
      )
    end

    context "A https://rule34.us/images/xx/xx/$md5.png URL" do
      strategy_should_work(
        "https://img2.rule34.us/images/23/66/236690fd962fa394edf9894450261dac.png",
        page_url: "https://rule34.us/index.php?r=posts/view&id=6204967",
        profile_url: nil,
        profile_urls: [],
        display_name: nil,
        username: nil,
        published_at: nil,
        updated_at: nil,
        image_urls: ["https://img2.rule34.us/images/23/66/236690fd962fa394edf9894450261dac.png"],
        tags: %w[sora kingdom_hearts rule_63 ai_generated brown_hair female genderswap_(mtf) nai_diffusion stable_diffusion],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "",
        media_files: [{ file_size: 503_358 }],
      )
    end

    context "A nonexistent post" do
      strategy_should_work(
        "https://rule34.us/index.php?r=posts/view&id=999999999",
        image_urls: [],
        page_url: "https://rule34.us/index.php?r=posts/view&id=999999999",
        profile_url: nil,
        profile_urls: [],
        display_name: nil,
        username: nil,
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "",
      )
    end
  end
end
