require "test_helper"

class WikiPageTest < ActiveSupport::TestCase
  context "A wiki page" do
    context "updated by a regular user" do
      setup do
        @user = create(:user)
        @wiki_page = as(@user) { create(:wiki_page, title: "HOT POTATO", other_names: "foo*bar baz") }
      end

      should "search by title" do
        assert_equal([@wiki_page], WikiPage.titled("hot potato"))
      end

      should "search other names with wildcards" do
        assert_search_equals(@wiki_page, other_names_match: "fo*")
      end

      should "create versions" do
        assert_difference("WikiPageVersion.count") do
          @wiki_page = as(@user) { create(:wiki_page, title: "xxx") }
        end

        assert_difference("WikiPageVersion.count") do
          travel(1.day) do
            as(@user) { @wiki_page.update!(title: "yyy") }
          end
        end
      end

      should "revert to a prior version" do
        travel(1.day) do
          as(@user) { @wiki_page.update!(title: "yyy") }
        end

        as(@user) { @wiki_page.revert_to(@wiki_page.versions.first, attributes: %i[title body other_names]) }

        assert_equal("hot_potato", @wiki_page.reload.title)
      end

      should "update its dtext links" do
        as(@user) { @wiki_page.update!(body: "[[long hair]]") }
        assert_equal(1, @wiki_page.dtext_links.size)
        assert_equal("wiki_link", @wiki_page.dtext_links.first.link_type)
        assert_equal("long_hair", @wiki_page.dtext_links.first.link_target)

        as(@user) { @wiki_page.update!(body: "http://www.google.com") }
        assert_equal(1, @wiki_page.dtext_links.size)
        assert_equal("external_link", @wiki_page.dtext_links.first.link_type)
        assert_equal("http://www.google.com", @wiki_page.dtext_links.first.link_target)

        as(@user) { @wiki_page.update!(body: "!post #1\n!asset #2") }
        assert_equal(2, @wiki_page.dtext_links.size)
        assert_equal("embedded_post", @wiki_page.dtext_links.embedded_post.first.link_type)
        assert_equal("1", @wiki_page.dtext_links.embedded_post.first.link_target)
        assert_equal("embedded_media_asset", @wiki_page.dtext_links.embedded_media_asset.first.link_type)
        assert_equal("2", @wiki_page.dtext_links.embedded_media_asset.first.link_target)

        as(@user) { @wiki_page.update!(body: "* !post #3\n* !asset #4") }
        assert_equal(2, @wiki_page.dtext_links.size)
        assert_equal("embedded_post", @wiki_page.dtext_links.embedded_post.first.link_type)
        assert_equal("3", @wiki_page.dtext_links.embedded_post.first.link_target)
        assert_equal("embedded_media_asset", @wiki_page.dtext_links.embedded_media_asset.first.link_type)
        assert_equal("4", @wiki_page.dtext_links.embedded_media_asset.first.link_target)

        as(@user) { @wiki_page.update!(body: "nothing") }
        assert_equal(0, @wiki_page.dtext_links.size)
      end
    end

    context "during body normalization" do
      context "normalize the body to NFC" do
        # \u00E9: é; \u0301: acute accent
        should normalize_attribute(:body).from("Poke\u0301mon").to("Pok\u00E9mon")
      end

      context "normalizing line endings and trim spaces" do
        should normalize_attribute(:body).from(" foo\nbar\n").to("foo\r\nbar")
        should normalize_attribute(:body).from(nil).to("")
      end

      should "default to an empty body" do
        assert_equal("", WikiPage.new.body)
      end
    end

    context "during body validation" do
      subject { build(:wiki_page) }

      should validate_length_of(:body).is_at_most(80_000)

      should "not allow more than #{WikiPage::MAX_LINKS} links" do
        valid_body = (1..WikiPage::MAX_LINKS).map { |i| "[[tag_#{i}]]" }.join(" ")
        assert_equal(true, build(:wiki_page, body: valid_body).valid?)

        invalid_wiki_page = build(:wiki_page, body: "#{valid_body} topic #1").tap(&:validate)
        assert_equal(["can't include more than #{WikiPage::MAX_LINKS} links"], invalid_wiki_page.errors[:body])
      end

      should "not allow links longer than 2048 bytes" do
        url = "https://www.example.com/".ljust(2048, "a")
        assert_equal(true, build(:wiki_page, body: url).valid?)

        wiki_page = build(:wiki_page, body: "#{url}a").tap(&:validate)
        assert_equal(["can't include links longer than 2048 bytes"], wiki_page.errors[:body])

        wiki_page = build(:wiki_page, body: "https://www.example.com/#{"あ" * 700}").tap(&:validate)
        assert_equal(["can't include links longer than 2048 bytes"], wiki_page.errors[:body])

        wiki_page = build(:wiki_page, body: "[[#{"a" * 3000}]]").tap(&:validate)
        assert_equal(["can't include links longer than 2048 bytes"], wiki_page.errors[:body])
      end

      should "allow editing pages that already have a link that is too long" do
        url = "https://www.example.com/#{"a" * 3000}"
        wiki_page = build(:wiki_page, body: url)

        as(create(:user)) do
          wiki_page.save!(validate: false)
          assert_equal(true, wiki_page.update(body: "#{url} touhou"))
          assert_equal(false, wiki_page.update(body: "#{url} #{url}b"))
        end

        assert_equal(["can't include links longer than 2048 bytes"], wiki_page.errors[:body])
      end
    end

    context "during other names validation" do
      subject { build(:wiki_page) }

      should normalize_attribute(:other_names).from(["   foo"]).to(["foo"])
      should normalize_attribute(:other_names).from(["foo   "]).to(["foo"])
      should normalize_attribute(:other_names).from(["___foo"]).to(["foo"])
      should normalize_attribute(:other_names).from(["foo___"]).to(["foo"])
      should normalize_attribute(:other_names).from(["foo\n"]).to(["foo"])
      should normalize_attribute(:other_names).from(["foo bar"]).to(["foo_bar"])
      should normalize_attribute(:other_names).from(["foo   bar"]).to(["foo_bar"])
      should normalize_attribute(:other_names).from(["foo___bar"]).to(["foo_bar"])
      should normalize_attribute(:other_names).from([" _Foo Bar_ "]).to(["Foo_Bar"])
      should normalize_attribute(:other_names).from(["foo 1", "bar 2"]).to(["foo_1", "bar_2"])
      should normalize_attribute(:other_names).from(["foo", nil, "", " ", "bar"]).to(["foo", "bar"])
      should normalize_attribute(:other_names).from([nil, "", " "]).to([])
      should normalize_attribute(:other_names).from(["pokémon".unicode_normalize(:nfd)]).to(["pokémon".unicode_normalize(:nfkc)])
      should normalize_attribute(:other_names).from(["ＡＢＣ"]).to(["ABC"])
      should normalize_attribute(:other_names).from(["foo", "foo"]).to(["foo"])
      should normalize_attribute(:other_names).from(%w[foo*bar baz baz 加賀（艦これ）]).to(%w[foo*bar baz 加賀(艦これ)])

      should normalize_attribute(:other_names).from("foo foo").to(["foo"])
      should normalize_attribute(:other_names).from("foo bar").to(["foo", "bar"])
      should normalize_attribute(:other_names).from("_foo_ Bar").to(["foo", "Bar"])

      should allow_value(80.times.to_a.map(&:to_s)).for(:other_names)
      should allow_value(["x" * 100]).for(:other_names)

      should_not allow_value(81.times.to_a.map(&:to_s)).for(:other_names)
      should_not allow_value(["x" * 101]).for(:other_names).with_message("can't have names more than 100 characters long")
    end

    context "when validating is_deleted and is_locked" do
      subject { build(:wiki_page) }

      should_not allow_values(nil, "no").for(:is_deleted).with_message("must be true or false")
      should_not allow_values(nil, "no").for(:is_locked).with_message("must be true or false")
    end

    context "during title validation" do
      should normalize_attribute(:title).from(" foo ").to("foo")
      should normalize_attribute(:title).from("~foo").to("foo")
      should normalize_attribute(:title).from("~~foo").to("foo")
      should normalize_attribute(:title).from("_~foo").to("foo")
      should normalize_attribute(:title).from("_foo").to("foo")
      should normalize_attribute(:title).from("foo_").to("foo")
      should normalize_attribute(:title).from("FOO").to("foo")
      should normalize_attribute(:title).from("foo__bar").to("foo_bar")
      should normalize_attribute(:title).from("foo___bar").to("foo_bar")
      should normalize_attribute(:title).from("___foo___bar___").to("foo_bar")
      should normalize_attribute(:title).from("foo bar").to("foo_bar")
      should normalize_attribute(:title).from(" Foo___   Bar ").to("foo_bar")

      should_not allow_value(nil).for(:title).on(:create).with_message("can't be blank")
      should_not allow_value("").for(:title).on(:create)
      should_not allow_value(" ").for(:title).on(:create)
      should_not allow_value("\u200B").for(:title).on(:create)
      should_not allow_value("___").for(:title).on(:create)
      should_not allow_value("-foo").for(:title).on(:create)
      should_not allow_value("/foo").for(:title).on(:create)
      should_not allow_value("foo*bar").for(:title).on(:create)
      should_not allow_value("foo,bar").for(:title).on(:create)
      should_not allow_value("foo\abar").for(:title).on(:create)
      should_not allow_value("café").for(:title).on(:create)
      should_not allow_value("東方").for(:title).on(:create)
      should_not allow_value("FAV:blah").for(:title).on(:create)
      should_not allow_value("X" * 171).for(:title).on(:create)
      should_not allow_value("new").for(:title).on(:create).with_message("'new' is a reserved name and cannot be used")
    end

    context "during body validation" do
      should normalize_attribute(:body).from(" foo ").to("foo")
      should normalize_attribute(:body).from("foo\tbar").to("foo bar")
      should normalize_attribute(:body).from("Pokémon".unicode_normalize(:nfd)).to("Pokémon".unicode_normalize(:nfc))

      should_not allow_value("").for(:body)
      should_not allow_value(" ").for(:body)
      should_not allow_value("\u200B").for(:body)
    end

    context "with other names" do
      should "not allow artist wikis to have other names" do
        tag = create(:artist_tag)
        wiki = build(:wiki_page, title: tag.name, other_names: ["blah"])

        assert_equal(false, wiki.valid?)
        assert_equal(["An artist wiki can't have other names"], wiki.errors[:base])
      end
    end
  end
end
