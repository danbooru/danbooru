require "test_helper"

class ApplicationHelperTest < ActionView::TestCase
  helper TagsHelper

  context "The application helper" do
    context "format_text method" do
      should "not raise an exception for invalid DText" do
        dtext = "\x00"

        assert_nothing_raised { format_text(dtext) }
        assert_equal("", format_text(dtext))
      end
    end

    context "diff_body_html method" do
      should "treat HTML tags as single tokens" do
        assert_equal("<del>&lt;i&gt;</del><ins>&lt;b&gt;</ins>foo<del>&lt;/i&gt;</del><ins>&lt;/b&gt;</ins> bar", diff_body_html({ body: "<b>foo</b> bar" }, { body: "<i>foo</i> bar" }, :body))
        assert_equal("a <del>&lt; b or c &gt;</del><ins>&lt; b and c &gt;</ins> d", diff_body_html({ body: "a < b and c > d" }, { body: "a < b or c > d" }, :body))
        assert_equal('x &lt;y<span class="paragraph-mark">¶</span><br>z&gt; <del>v</del><ins>w</ins>', diff_body_html({ body: "x <y\nz> w" }, { body: "x <y\nz> v" }, :body))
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

    context "link_to_wiki_or_artist method" do
      should "render a colorized, tooltip-enabled link for a regular tag" do
        tag = create(:copyright_tag, name: "touhou")
        link = link_to_wiki_or_artist(tag)

        assert_match(/#{Regexp.quote(wiki_page_path(tag.name))}/, link)
        assert_match(/tag-type-#{tag.category}/, link)
        assert_match(/data-tag-name="#{tag.name}"/, link)
      end

      should "render a colorized, tooltip-enabled link for an artist tag" do
        tag = create(:artist_tag, name: "some_artist")
        link = link_to_wiki_or_artist(tag)

        assert_match(/#{Regexp.quote(show_or_new_artists_path(name: tag.name))}/, link)
        assert_match(/tag-type-#{tag.category}/, link)
        assert_match(/data-tag-name="#{tag.name}"/, link)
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
