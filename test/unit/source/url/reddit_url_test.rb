require "test_helper"

module Source::Tests::URL
  class RedditUrlTest < ActiveSupport::TestCase
    context "Reddit URLs" do
      should be_image_url(
        "https://i.redd.it/p5utgk06ryq81.png",
        "https://preview.redd.it/qoyhz3o8yde71.jpg?width=1440&format=pjpg&auto=webp&s=5cbe3b0b097d6e7263761c461dae19a43038db22",
        "https://preview.redd.it/thank-you-for-the-great-responses-to-my-seika-drawings-here-v0-tvapvd0fph0d1.png?width=2549&format=png&auto=webp&s=115a8f1c99df4a0ddb8c61f769a28548abe4ee17",
        "https://external-preview.redd.it/92G2gkb545UNlA-PywJqM_F-4TT0xngvmf_gb9sFDqk.jpg?auto=webp&s=0f1e3d0603dbaabe1ead7352202d0de1653d76f6",
        "https://g.redditmedia.com/f-OWw5C5aVumPS4HXVFhTspgzgQB4S77mO-6ad0rzpg.gif?fm=mp4&mp4-fragmented=false&s=ed3d767bf3b0360a50ddd7f503d46225",
        "https://i.redditmedia.com/9cYFBDQ3QsqWnF9v7EhW5uOcQNHz1Ak9_E1zVNeSLek.png?s=6fee1bb56e7d926847dc3ece01a1ffd4",
        "https://www.reddit.com/media?url=https%3A%2F%2Fi.redd.it%2Fds05uzmtd6d61.jpg",
      )

      should be_page_url(
        "https://www.reddit.com/r/arknights/comments/ttyccp/maria_nearl_versus_the_leftarmed_knight_dankestsin/",
        "https://old.reddit.com/r/arknights/comments/ttyccp/maria_nearl_versus_the_leftarmed_knight_dankestsin/",
        "https://i.reddit.com/r/arknights/comments/ttyccp/maria_nearl_versus_the_leftarmed_knight_dankestsin/",
        "https://www.reddit.com/r/arknights/comments/ttyccp/",
        "https://www.reddit.com/comments/ttyccp",
        "https://www.reddit.com/gallery/ttyccp",
        "https://www.reddit.com/ttyccp",
        "https://redd.it/ttyccp",
        "https://www.reddit.com/r/tales/s/RtMDlrF5yo",
        "https://www.reddit.com/u/Ichxgofuri/s/9LfNfEg6ND",
        "https://www.redditmedia.com/mediaembed/wi4nfq",
        "https://www.reddit.com/r/BocchiTheRock/comments/1cruel0/comment/l43980q/",
        "https://www.reddit.com/comments/1cruel0/comment/l43980q/",
        "https://old.reddit.com/r/Xenoblade_Chronicles/comments/11etwdd/monolith_soft_2023_brochure_art/jahip48/",
        "https://www.reddit.com/user/blank_page_drawings/comments/nfjz0d/",
        "https://www.reddit.com/user/blank_page_drawings/comments/nfjz0d/a_sleepy_orc/",
        "https://www.reddit.com/user/bot-sleuth-bot/comments/1maop2p/comment/n5hefvn/",
        "https://www.reddit.com/user/TomaszPoliszuk/comments/je4h4x/magsafe_controller/g9ce8si/",
      )

      should be_profile_url(
        "https://www.reddit.com/user/xSlimes",
        "https://www.reddit.com/u/Valshier",
        "https://old.reddit.com/user/etm18boi/submitted",
      )

      should be_bad_source(
        "https://www.reddit.com/r/tales/s/RtMDlrF5yo",
        "https://www.reddit.com/u/Ichxgofuri/s/9LfNfEg6ND",
      )

      should parse_url("https://i.redd.it/p5utgk06ryq81.png").into(site_name: "Reddit")

      should parse_url("https://www.reddit.com/r/tales/s/RtMDlrF5yo").into(extractor_class: Source::Extractor::URLShortener)
      should parse_url("https://www.reddit.com/u/Ichxgofuri/s/9LfNfEg6ND").into(extractor_class: Source::Extractor::URLShortener)

      should parse_url("https://www.reddit.com/r/BocchiTheRock/comments/1cruel0/comment/l43980q/").into(extractor_class: Source::Extractor::RedditComment)
      should parse_url("https://www.reddit.com/r/BocchiTheRock/comments/1cruel0/").into(extractor_class: Source::Extractor::Reddit)
      should parse_url("https://www.reddit.com/user/bot-sleuth-bot/comments/1maop2p/comment/n5hefvn/").into(extractor_class: Source::Extractor::RedditComment)
      should parse_url("https://www.reddit.com/user/TomaszPoliszuk/comments/je4h4x/magsafe_controller/g9ce8si/").into(extractor_class: Source::Extractor::RedditComment)
    end

    should parse_url("https://i.redd.it/p5utgk06ryq81").into(full_image_url: nil)
    should parse_url("https://preview.redd.it/p5utgk06ryq81").into(full_image_url: nil)
    should parse_url("https://www.reddit.com/u/Ichxgofuri/s/9LfNfEg6ND").into(page_url: "https://www.reddit.com/u/Ichxgofuri/s/9LfNfEg6ND")
    should parse_url("https://www.reddit.com/user/bot-sleuth-bot/comments/1maop2p/comment/n5hefvn/").into(page_url: "https://www.reddit.com/user/bot-sleuth-bot/comments/1maop2p/comment/n5hefvn")
    should parse_url("https://www.reddit.com/user/TomaszPoliszuk/comments/je4h4x/magsafe_controller/g9ce8si/").into(page_url: "https://www.reddit.com/user/TomaszPoliszuk/comments/je4h4x/comment/g9ce8si")
    should parse_url("https://old.reddit.com/r/Xenoblade_Chronicles/comments/11etwdd/monolith_soft_2023_brochure_art/jahip48/").into(page_url: "https://www.reddit.com/r/Xenoblade_Chronicles/comments/11etwdd/comment/jahip48")
    should parse_url("https://www.reddit.com/r/arknights/comments/ttyccp/title/foo%20bar").into(comment_id: nil, page_url: "https://www.reddit.com/r/arknights/comments/ttyccp/title")
    should parse_url("https://www.reddit.com/r/arknights/comments/ttyccp/comment/foo%20bar").into(comment_id: nil, page_url: "https://www.reddit.com/r/arknights/comments/ttyccp")
    should parse_url("https://www.reddit.com/r/arknights/comments/foo%20bar").into(work_id: nil, page_url: nil, bad_source?: true)
    should parse_url("https://www.reddit.com/r/foo%20bar/comments/ttyccp").into(subreddit: nil, page_url: "https://www.reddit.com/comments/ttyccp")
    should parse_url("https://www.reddit.com/r/reddit.com/comments/6ewgt").into(page_url: "https://www.reddit.com/r/reddit.com/comments/6ewgt")
    should parse_url("https://www.reddit.com/r/tales/s/foo%20bar").into(share_id: nil, page_url: nil, bad_source?: true)
    should parse_url("https://www.reddit.com/user/foo%20bar").into(username: nil, profile_url: nil)
    should parse_url("https://www.reddit.com/login").into(page_url: nil)
    should parse_url("https://www.reddit.com/settings").into(page_url: nil)

    should parse_url("https://i.redd.it/x-.png").into(full_image_url: nil)
    should parse_url("https://preview.redd.it/my-title-v0-tvapvd0fph0d1.png?width=2549").into(title: "my-title-v0", full_image_url: "https://i.redd.it/tvapvd0fph0d1.png")

    should parse_url("https://www.reddit.com/user").into(work_id: nil, page_url: nil)
    should parse_url("https://www.reddit.com/u").into(work_id: nil, page_url: nil)
    should parse_url("https://www.reddit.com/r").into(work_id: nil, page_url: nil)
    should parse_url("https://www.reddit.com/gallery").into(work_id: nil, page_url: nil)
    should parse_url("https://www.reddit.com/comments").into(work_id: nil, page_url: nil)
    should parse_url("https://www.reddit.com/media").into(work_id: nil, page_url: nil)
    should parse_url("https://www.reddit.com/answers").into(work_id: nil, page_url: nil)
    should parse_url("https://www.reddit.com/media?url=https%3A%2F%2Fi.pximg.net%2Fimg-original%2Fimg%2F2014%2F10%2F03%2F18%2F10%2F20%2F46324488_p0.png").into(full_image_url: nil)
  end
end
