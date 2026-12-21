require "test_helper"

class DtextLinkTest < ActiveSupport::TestCase
  def assert_links(expected, record)
    assert_equal(expected, record.dtext_links.reload.pluck(:link_type, :link_target).sort)
  end

  context "Saving DText" do
    should "index the links in comments" do
      comment = create(:comment, body: "[[touhou]]")
      assert_links([%w[wiki_link touhou]], comment)

      comment.update!(body: "https://www.example.com")
      assert_links([%w[external_link https://www.example.com]], comment)

      comment.destroy!
      assert_equal(0, DtextLink.where(model_type: "Comment", model_id: comment.id).count)
    end

    should "index embedded posts in comments and dmails" do
      post = create(:post, rating: "g")

      assert_links([["embedded_post", post.id.to_s]], create(:comment, post: post, body: "!post ##{post.id}"))
      assert_links([["embedded_post", post.id.to_s]], create(:dmail, body: "!post ##{post.id}"))
    end

    should "index the links in both copies of a dmail" do
      sender, recipient = create_list(:user, 2)
      Dmail.create_split(from: sender, to: recipient, title: "test", body: "[[touhou]]")

      assert_links([%w[wiki_link touhou]], sender.dmails.sole)
      assert_links([%w[wiki_link touhou]], recipient.dmails.sole)
    end

    should "index the links in each wiki page version" do
      wiki_page = as(create(:user)) { create(:wiki_page, body: "[[touhou]]") }
      as(create(:user)) { wiki_page.update!(body: "[[vocaloid]]") }

      first, second = wiki_page.versions.order(:id).to_a
      assert_links([%w[wiki_link touhou]], first)
      assert_links([%w[wiki_link vocaloid]], second)
    end

    should "update the links in the last wiki page version when an edit is merged into it" do
      user = create(:user)
      wiki_page = as(user) { create(:wiki_page, body: "[[touhou]]") }
      as(user) { wiki_page.update!(body: "[[vocaloid]]") }

      assert_links([%w[wiki_link vocaloid]], wiki_page.versions.sole)
    end

    should "only change the links that were added or removed" do
      user = create(:user)
      wiki_page = as(user) { create(:wiki_page, body: "[[touhou]] [[vocaloid]]") }
      touhou_link = wiki_page.dtext_links.find_by!(link_target: "touhou")

      as(user) { wiki_page.update!(body: "[[touhou]] [[kantai collection]]") }

      assert_links([%w[wiki_link kantai_collection], %w[wiki_link touhou]], wiki_page)
      assert_equal(touhou_link, wiki_page.dtext_links.find_by!(link_target: "touhou"))
    end

    should "remove the links when they're all removed from the text" do
      user = create(:user)
      wiki_page = as(user) { create(:wiki_page, body: "[[touhou]]") }
      as(user) { wiki_page.update!(body: "touhou") }

      assert_links([], wiki_page)
    end

    should "save long links that are the same after being truncated once" do
      url = "https://www.example.com/#{"a" * 3000}"
      wiki_page = build(:wiki_page, body: "#{url}b #{url}c").tap { it.save!(validate: false) }

      assert_links([["external_link", url.first(2048)]], wiki_page)
    end

    should "truncate long links with non-ASCII characters" do
      url = "https://www.example.com/#{("一".."鿿").first(1500).join}"
      wiki_page = build(:wiki_page, body: url).tap { it.save!(validate: false) }

      assert_equal(url.first(698), wiki_page.dtext_links.sole.link_target)
    end
  end
end
