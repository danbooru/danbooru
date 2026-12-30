require "test_helper"

class PaginatorComponentTest < ViewComponent::TestCase
  def render_sequential_paginator(records, page: 1, limit: 3, page_limit: 100)
    records = records.paginate(page, limit: limit, page_limit: page_limit)
    with_request_url("/tags") { render_inline(SequentialPaginatorComponent.new(records: records)) }
  end

  def render_numbered_paginator(records, page: 1, limit: 3, page_limit: 100)
    records = records.paginate(page, limit: limit, page_limit: page_limit)
    with_request_url("/tags") { render_inline(NumberedPaginatorComponent.new(records: records)) }
  end

  def assert_page(expected_page, link)
    href = link.attr("href").value
    uri = Addressable::URI.parse(href)
    page = uri.query_values["page"]

    assert_equal(expected_page, page)
  end

  context "The PaginatorComponent" do
    context "when using sequential pagination" do
      setup do
        @tags = create_list(:tag, 10)
      end

      should "work with an aN page" do
        html = render_sequential_paginator(Tag.all, page: "a#{@tags[5].id}", limit: 3)

        assert_page("a#{@tags[5 + 3].id}", html.css("a[rel=prev]"))
        assert_page("b#{@tags[5 + 1].id}", html.css("a[rel=next]"))
      end

      should "work with a bN page" do
        html = render_sequential_paginator(Tag.all, page: "b#{@tags[5].id}", limit: 3)

        assert_page("a#{@tags[5 - 1].id}", html.css("a[rel=prev]"))
        assert_page("b#{@tags[5 - 3].id}", html.css("a[rel=next]"))
      end
    end

    context "when using numbered pagination" do
      context "for a search with 10 results" do
        setup do
          @tags = create_list(:tag, 10)
        end

        should "work for page 1" do
          html = render_numbered_paginator(Tag.all, page: 1, limit: 3)

          assert_css("span.paginator-prev")
          assert_page("2", html.css("a.paginator-next"))
        end

        should "work for page 2" do
          html = render_numbered_paginator(Tag.all, page: 2, limit: 3)

          assert_page("1", html.css("a.paginator-prev"))
          assert_page("3", html.css("a.paginator-next"))
        end

        should "work for page 4" do
          html = render_numbered_paginator(Tag.all, page: 4, limit: 3)

          assert_page("3", html.css("a.paginator-prev"))
          assert_css("span.paginator-next")
        end

        should "only show an ellipsis when pages are left out" do
          render_numbered_paginator(Tag.all, page: 5, limit: 1)
          assert_equal(("1".."10").to_a, page.all(".paginator-page, .paginator-current", visible: :all).map { |link| link.text.strip })
          assert_css("button.paginator-ellipsis:not(.mobile-only)", count: 0, visible: :all)

          render_numbered_paginator(Tag.all, page: 7, limit: 1)
          assert_css("button.paginator-ellipsis:not(.mobile-only)", count: 1, visible: :all)
        end

        should "hide the links to pages past the page limit" do
          html = render_numbered_paginator(Tag.all, page: 1, limit: 1, page_limit: 3)

          assert_equal(["2", "3"], html.css("a.paginator-page:not([hidden])").map { |link| link.text.strip })
          assert_equal(["4", "5"], html.css("a.paginator-page[hidden]").map { |link| link.text.strip })
        end
      end

      context "for the last page before the page limit" do
        setup do
          @tags = create_list(:tag, 10)
        end

        should "link to the previous page and switch to sequential pagination for the next page" do
          html = render_numbered_paginator(Tag.order(id: :desc), page: 3, limit: 3, page_limit: 3)

          assert_css("span.paginator-current", text: "3")
          assert_css("button.paginator-ellipsis")
          assert_page("2", html.css("a.paginator-prev"))
          assert_page("b#{@tags[1].id}", html.css("a.paginator-next"))
        end
      end

      context "for a search with zero results" do
        should "work for page 1" do
          render_numbered_paginator(Tag.none, page: 1, limit: 3)

          assert_css("span.paginator-current", text: "1")
          assert_css("span.paginator-prev")
          assert_css("span.paginator-next")
          assert_css("span", count: 3)
        end
      end

      context "for a search with an unknown number of pages" do
        should "show the unlimited paginator" do
          create(:tag)
          @tags = Tag.all
          @tags.stubs(:total_count).returns(Float::INFINITY)
          render_numbered_paginator(@tags, page: 1, limit: 1)

          assert_css("span.paginator-current", text: "1")
          assert_css("span.paginator-prev")
          assert_css("a.paginator-next")
          assert_css(".paginator a.paginator-page", count: 4, visible: :all)
        end

        should "not link to pages after a page that isn't full" do
          create(:tag)
          @tags = Tag.all
          @tags.stubs(:total_count).returns(Float::INFINITY)
          render_numbered_paginator(@tags, page: 1, limit: 200)

          assert_css("span.paginator-current", text: "1")
          assert_css("span.paginator-next")
          assert_css(".paginator a.paginator-page", count: 0, visible: :all)
        end
      end
    end
  end
end
