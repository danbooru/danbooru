require "test_helper"

class ArtistVersionsControllerTest < ActionDispatch::IntegrationTest
  context "An artist versions controller" do
    setup do
      @user = create(:gold_user)
      @builder = create(:builder_user)
      as(@builder) { @artist = create(:artist, name: "masao", url_string: "https://masao.deviantart.com") }
      as(@user) { @artist.update(name: "masao_(deleted)", is_deleted: true) }
      as(@builder) { @artist.update(name: "masao", is_deleted: false, group_name: "the_best", url_string: "https://www.deviantart.com/masao") }
    end

    context "index action" do
      setup do
        @versions = @artist.versions
      end

      should "render" do
        get artist_versions_path
        assert_response :success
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

      should "ignore orders with Unicode characters" do
        get artist_versions_path(search: { order: "id_aſc" })
        assert_response :success
      end

      should respond_to_search.with { @versions.reverse }
      should respond_to_search(name: "masao").with { [@versions[2], @versions[0]] }
      should respond_to_search(group_name: "the_best").with { @versions[2] }
      should respond_to_search(urls_include_any: "https://www.deviantart.com/masao").with { [@versions[2], @versions[1], @versions[0]] }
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
