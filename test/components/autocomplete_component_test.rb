require "test_helper"

class AutocompleteComponentTest < ViewComponent::TestCase
  def render_autocomplete(query, type)
    render_inline(AutocompleteComponent.new(autocomplete_service: AutocompleteService.new(query, type)))
  end

  context "The AutocompleteComponent" do
    should "render autocomplete results for a tag" do
      create(:tag, name: "blue_hair", category: Tag.categories.general, post_count: 123)
      render_autocomplete("blue", :tag)

      assert_css(".ui-menu-item[data-autocomplete-value='blue_hair']")
      assert_css(".ui-menu-item b", text: "blue")
      assert_css(".post-count", text: "123")
    end

    should "highlight each matching word of a tag" do
      create(:tag, name: "very_long_hair", post_count: 1)
      render_autocomplete("hair_lon", :tag)

      assert_equal(["lon", "hair"], page.all(".ui-menu-item[data-autocomplete-value='very_long_hair'] b").map(&:text))
    end

    should "highlight the matching part of a tag in a wildcard search" do
      create(:tag, name: "very_long_hair", post_count: 1)
      render_autocomplete("*long*", :tag)

      assert_equal(["long"], page.all(".ui-menu-item[data-autocomplete-value='very_long_hair'] b").map(&:text))
      assert_css(".ui-menu-item", text: "very long hair")
    end

    should "highlight the alias matching a wildcard search" do
      create(:tag, name: "blonde_hair", post_count: 1)
      create(:tag_alias, antecedent_name: "yellow_locks", consequent_name: "blonde_hair")
      render_autocomplete("*locks*", :tag)

      assert_css(".ui-menu-item[data-autocomplete-value='blonde_hair'] .autocomplete-antecedent", text: "yellow locks")
      assert_equal(["locks"], page.all(".autocomplete-antecedent b").map(&:text))
    end

    should "highlight the start of the abbreviation matching a slash search" do
      create(:tag, name: "very_long_hair", post_count: 1)
      render_autocomplete("/vl", :tag)

      assert_css(".ui-menu-item[data-autocomplete-value='very_long_hair'] .autocomplete-antecedent", text: "/vlh")
      assert_equal(["/vl"], page.all(".autocomplete-antecedent b").map(&:text))
    end

    should "highlight the start of the name in an artist search" do
      as(create(:user)) { create(:artist, name: "artgerm_lau") }
      render_autocomplete("artg", :artist)

      assert_equal(["artg"], page.all(".ui-menu-item[data-autocomplete-value='artgerm_lau'] b").map(&:text))
    end

    should "highlight the matching part of a pool name in a pool: search" do
      pool = as(create(:user)) { create(:pool, name: "my_favorite_pool") }
      render_autocomplete("pool:favorite", :tag_query)

      assert_css(".ui-menu-item[data-autocomplete-value='pool:my_favorite_pool'] a[href='/pools/#{pool.id}']", text: "my favorite pool")
      assert_equal(["favorite"], page.all(".ui-menu-item b").map(&:text))
    end

    should "highlight the matching words of a tag in an unaliased: search" do
      create(:tag, name: "very_long_hair", post_count: 1)
      render_autocomplete("unaliased:hair", :tag_query)

      assert_css(".ui-menu-item[data-autocomplete-value='unaliased:very_long_hair']")
      assert_equal(["hair"], page.all(".ui-menu-item b").map(&:text))
    end

    should "highlight the start of the value in other metatag searches" do
      render_autocomplete("rating:gen", :tag_query)

      assert_css(".ui-menu-item[data-autocomplete-value='rating:general']", text: "general")
      assert_equal(["gen"], page.all(".ui-menu-item b").map(&:text))
    end

    should "highlight the matching part of a name in a wildcard metatag search" do
      create(:user, name: "some_uploader")
      render_autocomplete("user:*upload*", :tag_query)

      assert_css(".ui-menu-item[data-autocomplete-value='user:some_uploader']", text: "some uploader")
      assert_equal(["upload"], page.all(".ui-menu-item b").map(&:text))
    end

    should "link mentions to the user and highlight the start of their name" do
      user = create(:gold_user, name: "some_uploader")
      render_autocomplete("some", :mention)

      assert_css(".ui-menu-item[data-autocomplete-value='@some_uploader'] a.user-gold[href='/users/#{user.id}']", text: "some uploader")
      assert_equal(["some"], page.all(".ui-menu-item b").map(&:text))
    end

    should "render autocomplete results for an emoji" do
      Danbooru.config.stubs(:dtext_emojis).returns({ "smile" => "😄" })
      service = AutocompleteService.new("smi", :emoji)

      render_inline(AutocompleteComponent.new(autocomplete_service: service))

      assert_css(".ui-menu-item[data-autocomplete-value=':smile:']")
      assert_css(".ui-menu-item emoji[data-name='smile']", text: "😄")
      assert_css(".ui-menu-item b", text: "smi")
    end

    should "render autocomplete results for an emoji whose name contains regex metacharacters" do
      Danbooru.config.stubs(:dtext_emojis).returns({ "a+b" => "✅" })
      service = AutocompleteService.new("a+b", :emoji)

      render_inline(AutocompleteComponent.new(autocomplete_service: service))

      assert_css(".ui-menu-item[data-autocomplete-value=':a+b:']")
      assert_css(".ui-menu-item b", text: "a+b")
    end
  end
end
