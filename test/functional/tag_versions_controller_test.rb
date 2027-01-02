require "test_helper"

class TagVersionsControllerTest < ActionDispatch::IntegrationTest
  context "The tag versions controller" do
    context "index action" do
      setup do
        @user = create(:user)
        @tag = create(:tag, name: "test", created_at: 6.months.ago, updated_at: 3.months.ago)
        travel_to(4.hours.ago) { @tag.update!(category: Tag.categories.character, updater: @user) }
        travel_to(3.hours.ago) { @tag.update!(is_deprecated: true, updater: @user) }
        travel_to(2.hours.ago) { @tag.update!(is_deprecated: false, updater: @user) }
      end

      should "list the versions" do
        get tag_versions_path

        assert_response :success
        assert_select "td", text: /test/
      end

      should "show the versions of a single tag" do
        other_tag = create(:tag, name: "other", created_at: 6.months.ago)
        other_tag.update!(category: Tag.categories.character, updater: create(:user))
        get tag_versions_path(search: { name_matches: @tag.name })

        assert_response :success
        assert_select "h1", text: "Tag History: test"
        assert_select "td a", text: "test"
        assert_select "td a", text: "other", count: 0
      end

      should "show the versions made by a single user" do
        other_tag = create(:tag, name: "other", created_at: 6.months.ago)
        other_tag.update!(category: Tag.categories.character, updater: create(:user))
        get tag_versions_path(search: { updater_id: @user.id })

        assert_response :success
        assert_select "h1", text: "Tag History: #{@user.pretty_name}"
        assert_select "td a", text: "test"
        assert_select "td a", text: "other", count: 0
      end

      should "show the versions of every tag matching a wildcard" do
        create(:tag_version, name: "hatsune_miku", tag: create(:tag, name: "hatsune_miku"))
        create(:tag_version, name: "hatsune_x", tag: create(:tag, name: "hatsune_x"))
        get tag_versions_path(search: { name_matches: "hatsune*" })

        assert_response :success
        assert_select "h1", text: "Tag History"
        assert_select ".tag-column a", text: "hatsune_miku"
        assert_select ".tag-column a", text: "hatsune_x"
        assert_select ".tag-column a", text: "test", count: 0
      end

      should "find no versions for an updater that doesn't exist" do
        get tag_versions_path(search: { updater_name: "does_not_exist" })
        assert_response :success
        assert_select "tbody tr", count: 0

        get tag_versions_path(search: { updater_name: "does_not_exist" }), as: :json
        assert_response :success
        assert_equal([], response.parsed_body)
      end

      should "render for a json response" do
        get tag_versions_path, as: :json

        assert_response :success
        assert_equal(@tag.versions.ids.reverse, response.parsed_body.pluck("id"))
      end

      should "order versions by ID or date" do
        versions = @tag.versions.order(:id).to_a
        versions.first.update!(updated_at: 1.hour.from_now)
        versions.last.update!(created_at: 1.year.ago)

        get tag_versions_path(search: { order: "id" }), as: :json
        assert_equal(versions.reverse.pluck(:id), response.parsed_body.pluck("id"))

        get tag_versions_path(search: { order: "id_asc" }), as: :json
        assert_equal(versions.pluck(:id), response.parsed_body.pluck("id"))

        get tag_versions_path(search: { order: "created_at" }), as: :json
        assert_equal(versions.sort_by(&:created_at).reverse.pluck(:id), response.parsed_body.pluck("id"))

        get tag_versions_path(search: { order: "created_at_asc" }), as: :json
        assert_equal(versions.sort_by(&:created_at).pluck(:id), response.parsed_body.pluck("id"))

        get tag_versions_path(search: { order: "updated_at" }), as: :json
        assert_equal(versions.sort_by(&:updated_at).reverse.pluck(:id), response.parsed_body.pluck("id"))

        get tag_versions_path(search: { order: "updated_at_asc" }), as: :json
        assert_equal(versions.sort_by(&:updated_at).pluck(:id), response.parsed_body.pluck("id"))
      end

      should "return 400 for a tag_id param that is an array or hash" do
        get tag_versions_path(tag_id: [@tag.id])
        assert_response 400

        get tag_versions_path(tag_id: { a: @tag.id })
        assert_response 400
      end

      should "return 400 for an updater_id param that is an array or hash" do
        get tag_versions_path(updater_id: [@user.id])
        assert_response 400

        get tag_versions_path(updater_id: { a: @user.id })
        assert_response 400
      end

      should "search for a list of tag IDs" do
        other_version = create(:tag_version)
        create(:tag_version)

        get tag_versions_path(search: { tag_id: "#{@tag.id},#{other_version.tag_id}" }), as: :json
        assert_response :success
        assert_equal([@tag.id, other_version.tag_id].sort, response.parsed_body.pluck("tag_id").uniq.sort)
      end

      should "search for a list of updater IDs" do
        other_version = create(:tag_version, updater: create(:user))
        create(:tag_version, updater: create(:user))

        get tag_versions_path(search: { updater_id: "#{@user.id},#{other_version.updater_id}" }), as: :json
        assert_response :success
        assert_equal([@user.id, other_version.updater_id].sort, response.parsed_body.pluck("updater_id").uniq.sort)
      end

      should "return 422 for a search[tag_id] param that is an array or hash" do
        get tag_versions_path(search: { tag_id: [@tag.id] })
        assert_response 422

        get tag_versions_path(search: { tag_id: { a: @tag.id }})
        assert_response 422
      end

      should "return 422 for a search[name_matches] param that is an array or hash" do
        get tag_versions_path(search: { name_matches: [@tag.name] })
        assert_response 422

        get tag_versions_path(search: { name_matches: { a: @tag.name }})
        assert_response 422
      end

      should "return 422 for a search[updater_id] param that is an array or hash" do
        get tag_versions_path(search: { updater_id: [@user.id] })
        assert_response 422

        get tag_versions_path(search: { updater_id: { a: @user.id }})
        assert_response 422
      end

      should "return 422 for a search[updater_name] param that is an array or hash" do
        get tag_versions_path(search: { updater_name: [@user.name] })
        assert_response 422

        get tag_versions_path(search: { updater_name: { a: @user.name }})
        assert_response 422
      end
    end

    context "show action" do
      setup do
        @user = create(:user)
        @tag = create(:tag)
        @tag.update!(category: Tag.categories.character, updater: @user)
      end

      should "render" do
        get tag_version_path(@tag.versions.last)
        assert_redirected_to tag_versions_path(search: { id: @tag.versions.last.id })
      end

      should "render for a json response" do
        get tag_version_path(@tag.versions.last), as: :json

        assert_response :success
        assert_equal(@tag.versions.last.id, response.parsed_body["id"])
        assert_equal(Tag.categories.character, response.parsed_body["category"])
      end
    end
  end
end
