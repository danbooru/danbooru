require "test_helper"

class DanbooruHTMLTest < ActiveSupport::TestCase
  context "Danbooru::HTML" do
    context ".parse_document!" do
      should "parse HTML to a document" do
        document = Danbooru::HTML.parse_document!("<title>foo</title><p>bar</p>")

        assert_instance_of(Nokogiri::HTML5::Document, document)
        assert_equal("foo", document.at("head title").text)
      end

      should "raise an error if the HTML can't be parsed" do
        error = assert_raises(Danbooru::HTML::Error) { Danbooru::HTML.parse_document!("<div>" * 1_000) }
        assert_equal("HTML is nested too deeply", error.message)
      end
    end

    context ".parse_fragment!" do
      should "parse HTML to a fragment" do
        fragment = Danbooru::HTML.parse_fragment!("<p>foo</p>")

        assert_instance_of(Nokogiri::HTML5::DocumentFragment, fragment)
        assert_equal("<p>foo</p>", fragment.to_html)
      end

      should "raise an error if the HTML is nested too deeply" do
        error = assert_raises(Danbooru::HTML::Error) { Danbooru::HTML.parse_fragment!("<div>" * 1_000) }
        assert_equal("HTML is nested too deeply", error.message)

        error = assert_raises(Danbooru::HTML::Error) { Danbooru::HTML.parse_fragment!("<div>" * 11, max_tree_depth: 10) }
        assert_equal("HTML is nested too deeply", error.message)
      end

      should "raise an error if an element has too many attributes" do
        html = "<p #{(1..401).map { |n| "a#{n}" }.join(" ")}>foo</p>"

        error = assert_raises(Danbooru::HTML::Error) { Danbooru::HTML.parse_fragment!(html) }
        assert_equal("HTML element has too many attributes", error.message)
      end

      # Nokogiri 1.19.7 and below don't have this limit.
      should "not raise any other error if the HTML has too many unclosed tags" do
        html = "<p><b #{(1..400).map { |n| "a#{n}" }.join(" ")}>#{"<p>x" * 700}"

        message = begin
          Danbooru::HTML.parse_fragment!(html)
          nil
        rescue Danbooru::HTML::Error => e
          e.message
        end

        assert_includes([nil, "HTML has too many unclosed tags"], message)
      end
    end

    context ".sanitize!" do
      should "sanitize the HTML with the given options" do
        assert_equal("<b>foo</b>bar", Danbooru::HTML.sanitize!("<b>foo</b><i>bar</i>", elements: ["b"]))
      end

      should "raise an error if the HTML can't be parsed" do
        error = assert_raises(Danbooru::HTML::Error) { Danbooru::HTML.sanitize!("<b>" * 11, elements: ["b"], parser_options: { max_tree_depth: 10 }) }
        assert_equal("HTML is nested too deeply", error.message)
      end
    end
  end
end
