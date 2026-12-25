require "test_helper"

class ApplicationHelperTest < ActionView::TestCase
  include TagsHelper

  context "The application helper" do
    context "format_text method" do
      should "not raise an exception for invalid DText" do
        dtext = "\x00"

        assert_nothing_raised { format_text(dtext) }
        assert_equal("", format_text(dtext))
      end

      should "remove the period at the end of the text with the strip_trailing_period option" do
        assert_equal("Bad quality", format_text("Bad quality. ", inline: true, strip_trailing_period: true))
        assert_equal("Bad quality", format_text("Bad quality", inline: true, strip_trailing_period: true))
        assert_equal("Bad quality.", format_text("Bad quality.", inline: true))
      end

      should "not remove periods from text that is only periods or ends in an ellipsis" do
        assert_equal(".", format_text(".", inline: true, strip_trailing_period: true))
        assert_equal("...", format_text("...", inline: true, strip_trailing_period: true))
        assert_equal("Bad quality...", format_text("Bad quality...", inline: true, strip_trailing_period: true))
      end
    end

    context "diff_body_html method" do
      should "treat HTML tags as single tokens" do
        assert_equal("<del>&lt;i&gt;</del><ins>&lt;b&gt;</ins>foo<del>&lt;/i&gt;</del><ins>&lt;/b&gt;</ins> bar", diff_body_html({ body: "<b>foo</b> bar" }, { body: "<i>foo</i> bar" }, :body))
        assert_equal("a <del>&lt; b or c &gt;</del><ins>&lt; b and c &gt;</ins> d", diff_body_html({ body: "a < b and c > d" }, { body: "a < b or c > d" }, :body))
        assert_equal("a &amp;<del>lt</del><ins>gt</ins>; b", diff_body_html({ body: "a &gt; b" }, { body: "a &lt; b" }, :body))
        assert_equal('x &lt;y<span class="paragraph-mark">¶</span><br>z&gt; <del>v</del><ins>w</ins>', diff_body_html({ body: "x <y\nz> w" }, { body: "x <y\nz> v" }, :body))
      end
    end

    context "humanized_time method" do
      should "format times relative to now" do
        travel_to(Time.zone.local(2024, 6, 15, 12, 0, 0)) do
          assert_equal("unknown", strip_tags(humanized_time(nil)))
          assert_equal("5 minutes ago", strip_tags(humanized_time(5.minutes.ago)))
          assert_equal("June 1st", strip_tags(humanized_time(2.weeks.ago)))
          assert_equal("December 15th, 2023", strip_tags(humanized_time(6.months.ago)))
          assert_equal("June 15th, 2022", strip_tags(humanized_time(2.years.ago)))
          assert_equal("in 5 minutes", strip_tags(humanized_time(5.minutes.from_now)))
          assert_equal("June 22nd, 2024", strip_tags(humanized_time(1.week.from_now)))
        end
      end

      should "leave out the year for dates in the current year in the user's time zone" do
        Time.use_zone("Eastern Time (US & Canada)") do
          travel_to(Time.zone.local(2020, 1, 5)) do
            assert_equal("December 31st, 2019", strip_tags(humanized_time(Time.zone.local(2019, 12, 31, 20))))
            assert_equal("January 1st", strip_tags(humanized_time(Time.zone.local(2020, 1, 1))))
          end
        end

        Time.use_zone("Tokyo") do
          travel_to(Time.zone.local(2020, 1, 5)) do
            assert_equal("January 1st", strip_tags(humanized_time(Time.zone.local(2020, 1, 1))))
          end
        end
      end
    end

    context "time_ago_in_words_tagged method" do
      should "shorten the units in compact mode" do
        freeze_time

        assert_equal("&lt;1m", strip_tags(time_ago_in_words_tagged(10.seconds.ago, compact: true)))
        assert_equal("5m", strip_tags(time_ago_in_words_tagged(5.minutes.ago, compact: true)))
        assert_equal("3h", strip_tags(time_ago_in_words_tagged(3.hours.ago, compact: true)))
        assert_equal("4d", strip_tags(time_ago_in_words_tagged(4.days.ago, compact: true)))
        assert_equal("2mo", strip_tags(time_ago_in_words_tagged(61.days.ago, compact: true)))
        assert_equal("3y", strip_tags(time_ago_in_words_tagged(3.years.ago, compact: true)))
        assert_equal("3 hours", strip_tags(time_ago_in_words_tagged(3.hours.from_now, compact: true)))
      end

      should "say whether the time is in the past or future" do
        freeze_time

        assert_equal("unknown", strip_tags(time_ago_in_words_tagged(nil)))
        assert_equal("5 minutes ago", strip_tags(time_ago_in_words_tagged(5.minutes.ago)))
        assert_equal("in 5 minutes", strip_tags(time_ago_in_words_tagged(5.minutes.from_now)))
      end
    end

    context "humanized_number method" do
      should "abbreviate large numbers" do
        assert_equal("999", humanized_number(999))
        assert_equal("1.0k", humanized_number(1_000))
        assert_equal("9.9k", humanized_number(9_900))
        assert_equal("10k", humanized_number(10_000))
        assert_equal("999k", humanized_number(999_999))
        assert_equal("1.0M", humanized_number(1_000_000))
        assert_equal("2.5M", humanized_number(2_500_000))
      end
    end

    context "duration_to_hhmmss method" do
      should "format durations" do
        assert_equal("0:01", duration_to_hhmmss(0.5))
        assert_equal("0:59", duration_to_hhmmss(59))
        assert_equal("1:00", duration_to_hhmmss(60))
        assert_equal("59:59", duration_to_hhmmss(3599))
      end
    end

    context "duration_to_hhmmssms method" do
      should "format durations" do
        assert_equal("0:00.000", duration_to_hhmmssms(0))
        assert_equal("0:01.500", duration_to_hhmmssms(1.5))
        assert_equal("59:59.000", duration_to_hhmmssms(3599))
        assert_equal("1:00:00.000", duration_to_hhmmssms(3600))
        assert_equal("1:02:03.250", duration_to_hhmmssms(3723.25))
        assert_equal("74:00:00.500", duration_to_hhmmssms(3.days + 2.hours + 0.5))
        assert_equal("1:00.000", duration_to_hhmmssms(59.9996))
        assert_equal("1:00:00.000", duration_to_hhmmssms(3599.9996))
      end
    end

    context "link_to_media_asset method" do
      should "render link" do
        media_asset = create(:media_asset, file_ext: "jpg")
        link = link_to_media_asset(media_asset)
        text = "#{ActiveSupport::NumberHelper.number_to_human_size(media_asset.file_size)} .#{media_asset.file_ext}, " \
               "#{media_asset.image_width}x#{media_asset.image_height}"

        assert_match(/#{Regexp.quote(media_asset_path(media_asset))}/, link)
        assert_match(/#{Regexp.quote(text)}/, link)
      end

      should "render link with duration" do
        media_asset = create(:media_asset, file_ext: "mp4", duration: 30)
        link = link_to_media_asset(media_asset)
        text = "#{ActiveSupport::NumberHelper.number_to_human_size(media_asset.file_size)} .#{media_asset.file_ext}, " \
               "#{media_asset.image_width}x#{media_asset.image_height} " \
               "(#{Danbooru::Helpers.duration_to_hhmmss(media_asset.duration)})"

        assert_match(/#{Regexp.quote(media_asset_path(media_asset))}/, link)
        assert_match(/#{Regexp.quote(text)}/, link)
      end
    end

    context "external_link_to method" do
      should "leave out the parts of the URL it's told to" do
        assert_equal("https://www.example.com/a", strip_tags(external_link_to("https://www.example.com/a")))
        assert_equal("www.example.com/a", strip_tags(external_link_to("https://www.example.com/a", strip: :scheme)))
        assert_equal("example.com/a", strip_tags(external_link_to("https://www.example.com/a", strip: :subdomain)))
        assert_equal("https://www...", strip_tags(external_link_to("https://www.example.com/a", truncate: 14)))
      end

      should "not link URLs that aren't http or https" do
        assert_equal("javascript:alert(1)", external_link_to("javascript:alert(1)"))
      end
    end

    context "link_to_wiki method" do
      should "link to pages with a numeric title by title instead of ID" do
        assert_includes(link_to_wiki("1234"), 'href="/wiki_pages/~1234"')
        assert_includes(link_to_wiki("touhou"), 'href="/wiki_pages/touhou"')
      end
    end

    context "link_to_tags method" do
      should "end with a link to the rest of the tags when there are too many" do
        tags = [create(:tag, name: "aaa"), create(:tag, name: "bbb"), create(:tag, name: "ccc")]

        assert_equal("aaa, bbb, and ccc", strip_tags(link_to_tags(tags, more_url: "/tags", max: 3)))
        assert_equal("aaa and 2 more", strip_tags(link_to_tags(tags, more_url: "/tags", max: 2)))
        assert_includes(link_to_tags(tags, more_url: "/tags", max: 2), '<a href="/tags">2 more</a>')
        assert_equal("aaa, bbb, and ccc", strip_tags(link_to_tags(tags, max: 2)))
      end
    end

    context "link_to_user method" do
      should "mark banned users" do
        assert_includes(link_to_user(create(:banned_user)), "user-banned")
        assert_not_includes(link_to_user(create(:user)), "user-banned")
      end

      should "show missing users as anonymous" do
        assert_equal("anonymous", link_to_user(nil))
      end
    end

    context "format_errors method" do
      should "only make a list when there's more than one error" do
        user = User.new
        user.errors.add(:base, "First error")
        assert_equal("First error", format_errors(user.errors))

        user.errors.add(:base, "Second error")
        assert_equal("* First error\n* Second error", format_errors(user.errors))
      end
    end

    context "data_attributes_for method" do
      should "format times and missing values for Javascript" do
        record = { created_at: Time.utc(2024, 1, 2, 3, 4, 5), parent_id: nil, is_deleted?: false }

        assert_equal({ "data-created-at": "2024-01-02T03:04:05.000000+00:00", "data-parent-id": "null", "data-is-deleted": false }, data_attributes_for(record, "data", record.keys))
      end
    end

    context "linkify_urls method" do
      should "linkify http and https URLs while escaping surrounding HTML" do
        result = linkify_urls("See HTTP://example.com/a and <script>alert(1)</script> javascript:alert(2)")

        assert_equal(true, result.html_safe?)
        assert_includes(result, '<a rel="external noreferrer nofollow" href="HTTP://example.com/a">HTTP://example.com/a</a>')
        assert_includes(result, "&lt;script&gt;alert(1)&lt;/script&gt;")
        assert_no_match(/href="javascript:/, result)
      end

      should "leave punctuation around URLs out of the links" do
        result = linkify_urls("See (https://example.com/a), <https://example.com/b>. Or https://example.com/c; https://example.com/d:")

        assert_equal(%w[https://example.com/a https://example.com/b https://example.com/c https://example.com/d], Nokogiri::HTML5.fragment(result).css("a").pluck("href"))
        assert_includes(result, %{(<a rel="external noreferrer nofollow" href="https://example.com/a">https://example.com/a</a>), &lt;})
      end

      should "handle nil and empty strings" do
        assert_equal("", linkify_urls(nil))
        assert_equal("", linkify_urls(""))
      end

      should "return plain text when exceeding max_urls" do
        two_urls = "https://example.com/1 https://example.com/2"
        assert_includes(linkify_urls(two_urls, max_urls: 2), "<a ")

        plain = linkify_urls(two_urls, max_urls: 1)
        assert_equal(two_urls, plain)
        assert_equal(false, plain.html_safe?)
      end
    end
  end
end
