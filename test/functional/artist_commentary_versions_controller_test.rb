require "test_helper"

class ArtistCommentaryVersionsControllerTest < ActionDispatch::IntegrationTest
  context "The artist commentary versions controller" do
    setup do
      @user = create(:member_user, created_at: 2.weeks.ago)
      @builder = create(:builder_user, created_at: 2.weeks.ago)
      as(@user) do
        @commentary = create(:artist_commentary, post: build(:post, tag_string: "hakurei_reimu", uploader: @user))
      end
      as(@builder) { @commentary.update(original_title: "traslated") }
      as(@user) { @commentary.update(original_title: "translated") }
    end

    context "index action" do
      setup do
        @versions = @commentary.versions
        as(@builder) do
          @other_commentary = create(:artist_commentary, post: build(:post, uploader: @builder))
        end
        @other_versions = @other_commentary.versions
      end

      should "list the versions" do
        get artist_commentary_versions_path

        assert_response :success
        assert_select "tbody tr", count: 4
        assert_select "#artist-commentary-version-#{@versions.last.id}", text: /translated/
      end

      should "mark the first version as new and escape HTML in it" do
        as(@user) { @new_commentary = create(:artist_commentary, original_title: "<b>title</b>", original_description: "a < b\nc") }
        as(@builder) { @new_commentary.update!(original_title: "<i>title</i>") }
        get artist_commentary_versions_path(search: { post_id: @new_commentary.post_id })

        assert_response :success
        assert_select "#artist-commentary-version-#{@new_commentary.versions.first.id}", text: %r{<b>title</b>.*a < b¶.*c.*New}m
        assert_select "#artist-commentary-version-#{@new_commentary.versions.last.id}", text: /New/, count: 0
        assert_select "tbody b, tbody i", text: "title", count: 0
      end

      should "return 422 for a text_matches param that isn't a string" do
        get artist_commentary_versions_path, params: { search: { text_matches: ["a", "b"] }}, as: :json
        assert_response 422
        assert_equal("text_matches must be a string", response.parsed_body["message"])

        get artist_commentary_versions_path, params: { search: { text_matches: { a: "b" }}}, as: :json
        assert_response 422
      end

      should "not return more than 200 versions per page in HTML, or 1000 in the API" do
        ArtistCommentaryVersion.insert_all(Array.new(200) { { post_id: @commentary.post_id, updater_id: @user.id, created_at: Time.zone.now, updated_at: Time.zone.now } }) # rubocop:disable Rails/SkipsModelValidations

        get artist_commentary_versions_path(limit: 1000), as: :json
        assert_response :success
        assert_equal(ArtistCommentaryVersion.count, response.parsed_body.size)

        get artist_commentary_versions_path(limit: 1000)
        assert_response :success
        assert_select "table.striped tbody tr", count: 200
      end

      should respond_to_search.with { @other_versions + @versions.reverse }
      should respond_to_search(original_title: "translated").with { @versions[2] }
      should respond_to_search(text_matches: "traslated").with { @versions[1] }

      should respond_to_search(post_id: -> { @commentary.post_id }).with { @versions.reverse }
      should respond_to_search(post_tags_match: "hakurei_reimu").with { @versions.reverse }
      should respond_to_search(post: { uploader: { level: User::Levels::BUILDER }}).with { @other_commentary.versions }
      should respond_to_search(updater_id: -> { @user.id }).with { [@versions[2], @versions[0]] }
      should respond_to_search(updater: { level: User::Levels::BUILDER }).with { [@other_versions[0], @versions[1]] }
    end

    context "show action" do
      should "render" do
        get artist_commentary_version_path(@commentary.versions.first)
        assert_redirected_to artist_commentary_versions_path(search: { post_id: @commentary.post_id })

        get artist_commentary_version_path(@commentary.versions.first), as: :json
        assert_response :success
      end
    end
  end
end
