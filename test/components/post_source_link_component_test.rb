require "test_helper"

class PostSourceLinkComponentTest < ViewComponent::TestCase
  def render_source_link(source, **options)
    render_inline(PostSourceLinkComponent.new(post: build(:post, source: source), **options))
  end

  context "The PostSourceLinkComponent" do
    should "link to the page URL for a web source" do
      render_source_link("https://i.pximg.net/img-original/img/2014/10/03/18/10/20/46324488_p0.png", classes: "source-link", site_icon_class: "h-3")

      assert_css("a.source-link[href='https://www.pixiv.net/artworks/46324488'][title='https://www.pixiv.net/artworks/46324488'] img.icon.h-3[src*='pixiv-logo']")
    end

    should "show a globe icon for a web source from an unrecognized site" do
      render_source_link("https://unknown.test/a.jpg", classes: "source-link")

      assert_css("a.source-link[href='https://unknown.test/a.jpg'][title='https://unknown.test/a.jpg'] .globe-icon")
    end

    should "link to a source search for a file source" do
      render_source_link('file://C:\\a "b".jpg', classes: "source-link")

      link = page.find("a.source-link")
      assert_equal(Rails.application.routes.url_helpers.posts_path(tags: 'source:"file://C:\\\\a \"b\".jpg"'), link[:href])
      assert_equal('file://C:\\a "b".jpg', link[:title])
      assert_css("a.source-link .file-lines-icon")
    end

    should "link to a source search for a text source" do
      render_source_link("some book", classes: "source-link")

      link = page.find("a.source-link")
      assert_equal(Rails.application.routes.url_helpers.posts_path(tags: 'source:"some book"'), link[:href])
      assert_equal("some book", link[:title])
      assert_css("a.source-link .file-pen-icon")
    end

    should "link to a source search for an invalid URL" do
      render_source_link("http://foo bar", classes: "source-link")

      link = page.find("a.source-link")
      assert_equal(Rails.application.routes.url_helpers.posts_path(tags: 'source:"http://foo bar"'), link[:href])
      assert_equal("http://foo bar", link[:title])
      assert_css("a.source-link .file-pen-icon")
    end

    should "link to a source:none search for a missing source" do
      render_source_link("", classes: "source-link")

      link = page.find("a.source-link")
      assert_equal(Rails.application.routes.url_helpers.posts_path(tags: "source:none"), link[:href])
      assert_equal("no source", link[:title])
      assert_css("a.source-link .link-slash-icon")
    end
  end
end
