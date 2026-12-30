require "test_helper"

class ArtistVersionsControllerTest < ActionDispatch::IntegrationTest
  context "An artist versions controller" do
    setup do
      @user = create(:gold_user)
      @builder = create(:builder_user)
      as(@builder) { @artist = create(:artist, name: "masao", url_string: "https://masao.deviantart.com") }
      as(@user) { @artist.update(name: "masao_(deleted)", is_deleted: true) }
      as(@builder) { @artist.update(name: "masao", is_deleted: false, group_name: "the_best", url_string: "https://www.deviantart.com/masao_art") }
    end

    context "index action" do
      setup do
        @versions = @artist.versions
      end

      should "list the versions" do
        get artist_versions_path

        assert_response :success
        assert_select "tbody tr", count: 3
        assert_select "#artist-version-#{@versions[1].id} a", text: "masao_(deleted)"
      end

      should "show what changed in each version" do
        get artist_versions_path

        assert_response :success
        assert_select "#artist-version-#{@versions[1].id} td.diff-body", text: /Rename:/
        assert_select "#artist-version-#{@versions[2].id} td.diff-body", text: /Group:[[:space:]]*the_best/
        assert_select "#artist-version-#{@versions[2].id} li.changed .removed", text: "https://www.deviantart.com/masao"
        assert_select "#artist-version-#{@versions[2].id} li.changed .added", text: "https://www.deviantart.com/masao_art"
      end

      should "show when the artist was deleted, banned, or lost a URL" do
        as(create(:user)) { @artist.update!(url_string: "") }
        as(create(:user)) { @artist.update!(is_banned: true) }
        as(create(:user)) { @artist.update!(is_banned: false) }
        get artist_versions_path

        assert_response :success
        statuses = @artist.versions.order(:id).map { |version| css_select("#artist-version-#{version.id} .version-statuses").map { |div| div.children.map(&:text).compact_blank } }
        assert_equal([[], [%w[Renamed Deleted]], [%w[Renamed URLs GroupName Undeleted]], [%w[URLs]], [%w[Banned]], [%w[Unbanned]]], statuses)
      end

      should "let members revert to a version when showing a single artist" do
        revert_link = "a[data-method=put][href='#{revert_artist_path(@artist, version_id: @versions[0].id)}']"

        get artist_versions_path(search: { artist_id: @artist.id })
        assert_response :success
        assert_select revert_link, count: 0

        get_auth artist_versions_path, @user
        assert_response :success
        assert_select revert_link, count: 0

        get_auth artist_versions_path(search: { artist_id: @artist.id }), @user
        assert_response :success
        assert_select revert_link, text: "Revert to"
      end

      should "display reordered other names" do
        as(@user) { @artist.update!(other_names: %w[alpha beta]) }
        as(@builder) { @artist.update!(other_names: %w[beta alpha]) }
        reordered = @artist.versions.order(:id).last

        get artist_versions_path, params: { search: { id: reordered.id }}
        assert_response :success
        assert_select "td.diff-body .diff-list li.unchanged", count: 2 do |names|
          assert_equal %w[beta alpha], names.map(&:text)
        end
      end

      should "only show the added name when a name was added without reordering the others" do
        as(@user) { @artist.update!(other_names: %w[alpha beta]) }
        as(@builder) { @artist.update!(other_names: %w[alpha beta something_else]) }

        get artist_versions_path(search: { id: @artist.versions.order(:id).last.id })
        assert_response :success
        assert_equal(["something_else"], css_select("td.diff-body .diff-list li").map(&:text))
      end

      should "not list the other names when only the group changed" do
        artist = as(@user) { create(:artist, other_names: %w[alpha beta]) }
        as(@builder) { artist.update!(group_name: "new_group") }

        get artist_versions_path(search: { id: artist.versions.order(:id).last.id })
        assert_response :success
        assert_select "td.diff-body ins", text: "new_group"
        assert_select "td.diff-body .diff-list li", count: 0
      end

      should "order versions with the same update time by ID" do
        versions = @versions.order(:id).to_a
        versions.values_at(1, 0, 2).each { |version| version.update_columns(updated_at: Time.utc(2026, 1, 1)) } # rubocop:disable Rails/SkipsModelValidations

        get artist_versions_path(search: { order: "updated_at_asc" }), as: :json
        assert_equal(versions.map(&:id), response.parsed_body.pluck("id"))

        get artist_versions_path(search: { order: "updated_at_desc" }), as: :json
        assert_equal(versions.map(&:id).reverse, response.parsed_body.pluck("id"))
      end

      should "ignore orders with Unicode characters" do
        get artist_versions_path(search: { order: "id_aſc" })
        assert_response :success
      end

      should respond_to_search.with { @versions.reverse }
      should respond_to_search(name: "masao").with { [@versions[2], @versions[0]] }
      should respond_to_search(group_name: "the_best").with { @versions[2] }
      should respond_to_search(urls_include_any: "https://www.deviantart.com/masao").with { [@versions[1], @versions[0]] }
      should respond_to_search(is_deleted: "true").with { @versions[1] }
      should respond_to_search(order: "id_asc").with { @versions.to_a }
      should respond_to_search(order: "name").with { [@versions[1], @versions[2], @versions[0]] }

      should respond_to_search(updater_id: -> { @user.id }).with { @versions[1] }
      should respond_to_search(updater_name: -> { @builder.name }).with { [@versions[2], @versions[0]] }
      should respond_to_search(updater: { level: User::Levels::BUILDER }).with { [@versions[2], @versions[0]] }
      should respond_to_search(artist: { name: "masao" }).with { @versions.reverse }
      should respond_to_search(artist: { name: "doesntexist" }).with { [] }

      context "for a banned artist" do
        setup do
          as(@builder) { @artist.update!(is_banned: true) }
        end

        context "as an anonymous user" do
          should respond_to_search.with { [] }
        end

        context "as a member" do
          should respond_to_search.as_user { create(:user) }.with { @artist.versions.reverse }
        end
      end
    end

    context "show action" do
      should "render" do
        get artist_version_path(@artist.versions.first)
        assert_redirected_to artist_versions_path(search: { artist_id: @artist.id })

        get artist_version_path(@artist.versions.first), as: :json
        assert_response :success
      end

      should "not show versions of banned artists to anonymous users" do
        as(@builder) { @artist.update!(is_banned: true) }
        get artist_version_path(@artist.versions.first), as: :json
        assert_response 404
      end
    end
  end
end
