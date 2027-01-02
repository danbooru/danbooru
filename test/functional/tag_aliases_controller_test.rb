require "test_helper"

class TagAliasesControllerTest < ActionDispatch::IntegrationTest
  context "The tag aliases controller" do
    setup do
      @tag_alias = create(:tag_alias, antecedent_name: "aaa", consequent_name: "bbb")
    end

    context "index action" do
      should "search by a list of categories" do
        get tag_aliases_path, params: { search: { category: [Tag.categories.artist.to_s, Tag.categories.general.to_s] }}, as: :json
        assert_response :success
        assert_includes(response.parsed_body.pluck("id"), @tag_alias.id)

        get tag_aliases_path, params: { search: { category: [Tag.categories.artist.to_s] }}, as: :json
        assert_response :success
        assert_not_includes(response.parsed_body.pluck("id"), @tag_alias.id)

        get tag_aliases_path, params: { search: { category: "#{Tag.categories.artist},#{Tag.categories.general}" }}, as: :json
        assert_response :success
        assert_includes(response.parsed_body.pluck("id"), @tag_alias.id)
      end

      should "return nothing for an approver_name that doesn't exist" do
        get tag_aliases_path, params: { search: { approver_name: "no_such_user" }}, as: :json
        assert_response :success
        assert_equal([], response.parsed_body)
      end

      should "sort by the antecedent tag's post count when searching by category" do
        create(:tag, name: "cat", post_count: 100)
        create(:tag, name: "feline", post_count: 1)
        create(:tag, name: "dog", post_count: 50)
        create(:tag, name: "canine", post_count: 200)
        cat_alias = create(:tag_alias, antecedent_name: "cat", consequent_name: "feline")
        dog_alias = create(:tag_alias, antecedent_name: "dog", consequent_name: "canine")

        get tag_aliases_path, params: { search: { category: Tag.categories.general, order: "antecedent_tag_count" }}, as: :json
        assert_response :success
        assert_equal([cat_alias.id, dog_alias.id, @tag_alias.id, @unrelated_alias.id], response.parsed_body.pluck("id"))
      end

      should "find tags with a backslash in the name" do
        tag_alias = create(:tag_alias, antecedent_name: "\\m/", consequent_name: "horns_sign")
        create(:tag_alias, antecedent_name: "m/", consequent_name: "foo")

        get tag_aliases_path(search: { name_matches: "\\m/" }), as: :json
        assert_equal([tag_alias.id], response.parsed_body.pluck("id"))

        get tag_aliases_path(search: { antecedent_name_ilike: "\\m/" }), as: :json
        assert_equal([tag_alias.id], response.parsed_body.pluck("id"))
      end

      should "find an alias with a backslash in its name through the link in the listing" do
        tag_alias = create(:tag_alias, antecedent_name: "\\o/", consequent_name: "banzai")
        create(:tag_alias, antecedent_name: "xo/", consequent_name: "foo")

        get tag_aliases_path
        assert_response :success
        link = css_select("#tag-alias-#{tag_alias.id} td:first-child a").find { |node| node.text == "»" }

        get link["href"]
        assert_response :success
        assert_select "tbody tr", count: 1
        assert_select "#tag-alias-#{tag_alias.id}"
      end

      should "return 422 for a name_matches param that isn't a string" do
        get tag_aliases_path, params: { search: { name_matches: ["a", "b"] }}, as: :json
        assert_response 422
        assert_equal("name_matches must be a string", response.parsed_body["message"])

        get tag_aliases_path, params: { search: { name_matches: { a: "b" }}}, as: :json
        assert_response 422
      end

      should "return 422 for a category param that's a hash" do
        get tag_aliases_path, params: { search: { category: { a: "1" }}}, as: :json
        assert_response 422
        assert_equal("category must be a list of integers", response.parsed_body["message"])
      end

      should "return 422 for an antecedent_tag param that isn't a hash" do
        get tag_aliases_path(search: { antecedent_tag: "foo" })

        assert_response 422
        assert_select "#page", text: /antecedent_tag must be a hash/
      end

      setup do
        @user = create(:builder_user)
        as(@user) do
          @forum_topic = create(:forum_topic, title: "Touhou BUR")
          @forum_post = create(:forum_post, topic: @forum_topic, body: "because")
        end
        @antecedent_tag = create(:copyright_tag, name: "touhou", post_count: 1000)
        @consequent_tag = create(:copyright_tag, name: "touhou_project", post_count: 10)
        @antecedent_wiki = create(:wiki_page, title: "touhou", body: "zun project")
        @consequent_wiki = create(:wiki_page, title: "touhou_project")

        @other_alias = create(:tag_alias, antecedent_name: "touhou", consequent_name: "touhou_project", creator: @user, status: "deleted", forum_topic: @forum_topic, forum_post: @forum_post)
        @unrelated_alias = create(:tag_alias, antecedent_name: "yellow_hair", consequent_name: "blonde_hair")
      end

      should "list the aliases" do
        get tag_aliases_path

        assert_response :success
        assert_select "td", text: /touhou_project/
      end

      should respond_to_search.with { [@unrelated_alias, @other_alias, @tag_alias] }
      should respond_to_search(antecedent_name: "aaa").with { @tag_alias }
      should respond_to_search(consequent_name: "bbb").with { @tag_alias }
      should respond_to_search(status: "deleted").with { @other_alias }
      should respond_to_search(antecedent_name_matches: " YELLOW HAIR ").with { @unrelated_alias }
      should respond_to_search(consequent_name_matches: " blonde hair ").with { @unrelated_alias }
      should respond_to_search(name_matches: "*hair").with { @unrelated_alias }
      should respond_to_search(name_matches: "bbb").with { @tag_alias }

      should respond_to_search(order: "name").with { [@tag_alias, @other_alias, @unrelated_alias] }

      should "order aliases by when they were created or updated" do
        @tag_alias.update!(updated_at: 1.hour.from_now)
        @other_alias.update!(created_at: 1.hour.from_now, updated_at: 1.hour.ago)

        get tag_aliases_path(search: { order: "created_at" }), as: :json
        assert_equal([@other_alias.id, @unrelated_alias.id, @tag_alias.id], response.parsed_body.pluck("id"))

        get tag_aliases_path(search: { order: "updated_at" }), as: :json
        assert_equal([@tag_alias.id, @unrelated_alias.id, @other_alias.id], response.parsed_body.pluck("id"))
      end

      should "use the default order when the order is an array or hash" do
        get tag_aliases_path(format: :json, search: { order: ["name"] })
        assert_response :success
        assert_equal([@unrelated_alias.id, @other_alias.id, @tag_alias.id], response.parsed_body.pluck("id"))

        get tag_aliases_path(format: :json, search: { order: { x: "name" }})
        assert_response :success
        assert_equal([@unrelated_alias.id, @other_alias.id, @tag_alias.id], response.parsed_body.pluck("id"))
      end

      should "order aliases by tag count" do
        @tag_alias.antecedent_tag.update!(post_count: 1)
        @tag_alias.consequent_tag.update!(post_count: 2000)

        get tag_aliases_path(search: { order: "antecedent_tag_count" }), as: :json
        assert_equal([@other_alias.id, @tag_alias.id, @unrelated_alias.id], response.parsed_body.pluck("id"))

        get tag_aliases_path(search: { order: "consequent_tag_count" }), as: :json
        assert_equal([@tag_alias.id, @other_alias.id, @unrelated_alias.id], response.parsed_body.pluck("id"))
      end

      context "using includes" do
        should respond_to_search(antecedent_tag: { post_count: 1000 }).with { @other_alias }
        should respond_to_search(consequent_tag: { category: Tag.categories.copyright }).with { @other_alias }
        should respond_to_search(has_antecedent_tag: "true").with { @other_alias }
        should respond_to_search(has_consequent_tag: "false").with { [@unrelated_alias, @tag_alias] }
        should respond_to_search(antecedent_wiki: { body_matches: "zun project" }).with { @other_alias }
        should respond_to_search(has_consequent_wiki: "true").with { @other_alias }
        should respond_to_search(forum_topic: { title_matches: "Touhou BUR" }).with { @other_alias }
        should respond_to_search(forum_post: { body: "because" }).with { @other_alias }
        should respond_to_search(creator_name: -> { @user.name }).with { @other_alias }
        should respond_to_search(creator: { level: User::Levels::BUILDER }).with { @other_alias }
      end
    end

    context "show action" do
      should "show both tags" do
        get tag_alias_path(@tag_alias)

        assert_response :success
        assert_select "a", text: "aaa"
        assert_select "a", text: "bbb"
      end
    end

    context "show action for a request made on the forum" do
      should "show the reason and link to the forum topic" do
        topic = create(:forum_topic)
        tag_alias = create(:tag_alias, forum_topic: topic)
        tag_alias.update_columns(reason: "because [b]reasons[/b]") # rubocop:disable Rails/SkipsModelValidations

        get tag_alias_path(tag_alias)
        assert_response :success
        assert_select "a[href='#{forum_topic_path(topic)}']", text: "topic ##{topic.id}"
        assert_select ".prose strong", text: "reasons"
      end
    end

    context "including forum posts" do
      setup do
        @topic = create(:mod_up_forum_topic)
        @hidden_alias = create(:tag_alias, forum_topic: @topic, forum_post: create(:forum_post, topic: @topic))
        @deleted_alias = create(:tag_alias, forum_post: create(:forum_post, is_deleted: true))
      end

      should "not include forum posts or topics the user can't see" do
        get_auth tag_aliases_path(search: { id: @hidden_alias.id }, only: "id,forum_topic[title],forum_post[body]"), create(:user), as: :json
        assert_equal(%w[id], response.parsed_body.sole.keys)

        get_auth tag_alias_path(@hidden_alias, only: "id,forum_topic[title],forum_post[body]"), create(:user), as: :json
        assert_equal(%w[id], response.parsed_body.keys)

        get_auth tag_aliases_path(search: { id: @deleted_alias.id }, only: "id,forum_post[body]"), create(:user), as: :json
        assert_equal(%w[id], response.parsed_body.sole.keys)
      end

      should "include forum posts and topics the user can see" do
        get_auth tag_aliases_path(search: { id: @hidden_alias.id }, only: "id,forum_topic[title],forum_post[body]"), create(:moderator_user), as: :json
        assert_equal(@topic.title, response.parsed_body.sole.dig("forum_topic", "title"))
        assert_equal(@topic.forum_posts.sole.body, response.parsed_body.sole.dig("forum_post", "body"))
      end
    end
  end
end
