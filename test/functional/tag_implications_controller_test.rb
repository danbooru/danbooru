require "test_helper"

class TagImplicationsControllerTest < ActionDispatch::IntegrationTest
  context "The tag implications controller" do
    setup do
      @tag_implication = create(:tag_implication, antecedent_name: "aaa", consequent_name: "bbb")
    end

    context "index action" do
      setup do
        @user = create(:builder_user)
        as(@user) do
          @forum_topic = create(:forum_topic, title: "Weapon BUR")
          @forum_post = create(:forum_post, topic: @forum_topic, body: "because")
        end
        @antecedent_tag = create(:copyright_tag, name: "cannon", post_count: 10)
        @consequent_tag = create(:copyright_tag, name: "weapon", post_count: 1000)
        @antecedent_wiki = create(:wiki_page, title: "cannon", body: "made of fun")
        @consequent_wiki = create(:wiki_page, title: "weapon")

        @other_implication = create(:tag_implication, antecedent_name: "cannon", consequent_name: "weapon", creator: @user, status: "deleted", forum_topic: @forum_topic, forum_post: @forum_post)
        @unrelated_implication = create(:tag_implication, antecedent_name: "cat_ears", consequent_name: "animal_ears")
      end

      should "list the implications" do
        get tag_implications_path

        assert_response :success
        assert_select "td", text: /animal_ears/
      end

      should respond_to_search.with { [@unrelated_implication, @other_implication, @tag_implication] }
      should respond_to_search(antecedent_name: "aaa").with { @tag_implication }
      should respond_to_search(consequent_name: "bbb").with { @tag_implication }
      should respond_to_search(status: "deleted").with { @other_implication }
      should respond_to_search(antecedent_name_matches: " CAT EARS ").with { @unrelated_implication }
      should respond_to_search(consequent_name_matches: " animal ears ").with { @unrelated_implication }

      should "search for all implications above or below a tag" do
        kemonomimi_implication = create(:tag_implication, antecedent_name: "animal_ears", consequent_name: "kemonomimi_mode")

        get tag_implications_path(search: { implied_from: "cat_ears" }), as: :json
        assert_equal([kemonomimi_implication.id, @unrelated_implication.id], response.parsed_body.pluck("id"))

        get tag_implications_path(search: { implied_from: "animal_ears" }), as: :json
        assert_equal([kemonomimi_implication.id], response.parsed_body.pluck("id"))

        get tag_implications_path(search: { implied_to: "kemonomimi_mode" }), as: :json
        assert_equal([kemonomimi_implication.id, @unrelated_implication.id], response.parsed_body.pluck("id"))

        get tag_implications_path(search: { implied_to: "animal_ears" }), as: :json
        assert_equal([@unrelated_implication.id], response.parsed_body.pluck("id"))
      end

      should "search for the implications above or below a tag typed with spaces and capitals" do
        get tag_implications_path(search: { implied_from: "Cat Ears" }), as: :json
        assert_response :success
        assert_equal([@unrelated_implication.id], response.parsed_body.pluck("id"))

        get tag_implications_path(search: { implied_to: "Animal Ears" }), as: :json
        assert_response :success
        assert_equal([@unrelated_implication.id], response.parsed_body.pluck("id"))
      end

      should "search for the implications above or below any of the tags in a list" do
        get tag_implications_path(format: :json, search: { implied_from: %w[aaa cat_ears] })
        assert_response :success
        assert_equal([@unrelated_implication.id, @tag_implication.id], response.parsed_body.pluck("id"))

        get tag_implications_path(format: :json, search: { implied_to: %w[bbb animal_ears] })
        assert_response :success
        assert_equal([@unrelated_implication.id, @tag_implication.id], response.parsed_body.pluck("id"))
      end

      context "using includes" do
        should respond_to_search(antecedent_tag: { post_count: 10 }).with { @other_implication }
        should respond_to_search(consequent_tag: { category: Tag.categories.copyright }).with { @other_implication }
        should respond_to_search(has_antecedent_tag: "true").with { @other_implication }
        should respond_to_search(has_consequent_tag: "false").with { [@unrelated_implication, @tag_implication] }
        should respond_to_search(antecedent_wiki: { body_matches: "made of fun" }).with { @other_implication }
        should respond_to_search(has_consequent_wiki: "true").with { @other_implication }
        should respond_to_search(forum_topic: { title_matches: "Weapon BUR" }).with { @other_implication }
        should respond_to_search(forum_post: { body: "because" }).with { @other_implication }
        should respond_to_search(creator_name: -> { @user.name }).with { @other_implication }
        should respond_to_search(creator: { level: User::Levels::BUILDER }).with { @other_implication }
      end

      should "sort by the antecedent tag's post count when searching by category" do
        create(:tag, name: "cat", post_count: 100)
        create(:tag, name: "feline", post_count: 1)
        create(:tag, name: "dog", post_count: 50)
        create(:tag, name: "canine", post_count: 200)
        cat_implication = create(:tag_implication, antecedent_name: "cat", consequent_name: "feline")
        dog_implication = create(:tag_implication, antecedent_name: "dog", consequent_name: "canine")

        get tag_implications_path, params: { search: { category: Tag.categories.general, order: "antecedent_tag_count" }}, as: :json
        assert_response :success
        assert_equal([cat_implication.id, dog_implication.id, @tag_implication.id, @unrelated_implication.id], response.parsed_body.pluck("id"))
      end

      should "sort by tag count when filtering by both tags' categories" do
        create(:meta_tag, name: "ccc", post_count: 10)
        create(:meta_tag, name: "ddd", post_count: 300)
        create(:meta_tag, name: "eee", post_count: 20)
        create(:meta_tag, name: "fff", post_count: 200)
        create(:tag_implication, antecedent_name: "ccc", consequent_name: "ddd")
        create(:tag_implication, antecedent_name: "eee", consequent_name: "fff")
        categories = { antecedent_tag: { category: Tag.categories.meta }, consequent_tag: { category: Tag.categories.meta }}

        get tag_implications_path(search: { order: "antecedent_tag_count", **categories })
        assert_response :success
        assert_equal(%w[eee ccc], css_select("td.from-column a[href^='/posts']").map(&:text))

        get tag_implications_path(search: { order: "consequent_tag_count", **categories })
        assert_response :success
        assert_equal(%w[ccc eee], css_select("td.from-column a[href^='/posts']").map(&:text))
      end
    end

    context "show action" do
      should "show both tags" do
        get tag_implication_path(@tag_implication)

        assert_response :success
        assert_select "a", text: "aaa"
        assert_select "a", text: "bbb"
      end
    end

    context "show action for a request made on the forum" do
      should "show the reason and link to the forum topic" do
        topic = create(:forum_topic)
        tag_implication = create(:tag_implication, forum_topic: topic)
        tag_implication.update_columns(reason: "because [b]reasons[/b]") # rubocop:disable Rails/SkipsModelValidations

        get tag_implication_path(tag_implication)
        assert_response :success
        assert_select "a[href='#{forum_topic_path(topic)}']", text: "topic ##{topic.id}"
        assert_select ".prose strong", text: "reasons"
      end
    end
  end
end
