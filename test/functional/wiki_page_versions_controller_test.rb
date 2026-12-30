require "test_helper"

class WikiPageVersionsControllerTest < ActionDispatch::IntegrationTest
  context "The wiki page versions controller" do
    setup do
      @user = create(:user)
      @builder = create(:builder_user)
      as(@user) { @wiki_page = create(:wiki_page) }
      as(@builder) { @wiki_page.update(title: "supreme", body: "blah", other_names: ["not_this"]) }
      as(@user) { @wiki_page.update(body: "blah blah") }
    end

    context "index action" do
      setup do
        @versions = @wiki_page.versions
      end

      should "render" do
        get wiki_page_versions_path
        assert_response :success
        assert_select "#wiki-page-version-#{@versions.first.id}"
        assert_select "#wiki-page-version-#{@versions.last.id}"
      end

      should "not return more than 200 versions per page in HTML, or 1000 in the API" do
        WikiPageVersion.insert_all(Array.new(200) { { wiki_page_id: @wiki_page.id, updater_id: @user.id, title: @wiki_page.title, body: "foo", is_locked: false, created_at: Time.zone.now, updated_at: Time.zone.now } }) # rubocop:disable Rails/SkipsModelValidations

        get wiki_page_versions_path(limit: 1000), as: :json
        assert_response :success
        assert_equal(WikiPageVersion.count, response.parsed_body.size)

        get wiki_page_versions_path(limit: 1000)
        assert_response :success
        assert_select "tr[id^=wiki-page-version-]", count: 200
      end

      should respond_to_search.with { @versions.reverse }
      should respond_to_search(title_like: "supreme").with { [@versions[2], @versions[1]] }
      should respond_to_search(body_matches: "blah").with { [@versions[2], @versions[1]] }
      should respond_to_search(other_names_include_any: "not_this").with { [@versions[2], @versions[1]] }

      context "using includes" do
        should respond_to_search(wiki_page_id: -> { @wiki_page.id }).with { @versions.reverse }
        should respond_to_search(wiki_page_id: 0).with { [] }
        should respond_to_search(updater_id: -> { @user.id }).with { [@versions[2], @versions[0]] }
        should respond_to_search(updater_name: -> { @builder.name }).with { @versions[1] }
        should respond_to_search(updater: { level: User::Levels::BUILDER }).with { @versions[1] }
      end

      should "show when the page was deleted or locked" do
        wiki_page = as(@user) { create(:wiki_page) }
        as(create(:builder_user)) { wiki_page.update!(is_deleted: true) }
        as(create(:builder_user)) { wiki_page.update!(is_deleted: false, is_locked: true) }
        as(create(:builder_user)) { wiki_page.update!(is_locked: false) }
        get wiki_page_versions_path(search: { wiki_page_id: wiki_page.id })

        assert_response :success
        statuses = wiki_page.versions.order(:id).drop(1).map { |version| css_select("#wiki-page-version-#{version.id} .version-statuses").first.children.map(&:text).compact_blank }
        assert_equal([%w[Deleted], %w[Undeleted Locked], %w[Unlocked]], statuses)
      end

      should "show reordered other names as a change" do
        wiki_page = as(@user) { create(:wiki_page, other_names: ["aaa", "bbb"]) }
        as(@builder) { wiki_page.update!(other_names: ["bbb", "aaa"]) }
        version = wiki_page.versions.order(:id).last

        get wiki_page_versions_path, params: { search: { wiki_page_id: wiki_page.id }}
        assert_response :success
        assert_select "#wiki-page-version-#{version.id} .version-statuses", text: /OtherNames/
      end
    end

    context "show action" do
      should "render" do
        get wiki_page_version_path(@wiki_page.versions.second)

        assert_response :success
        assert_select "#wiki-page-title", text: "supreme"
        assert_select "#wiki-page-body", text: "blah"
        assert_select ".fineprint a.user", text: @builder.pretty_name
      end
    end

    context "show action for the first version" do
      should "say when the page was created, without a link to compare it to an earlier version" do
        get wiki_page_version_path(@wiki_page.versions.first)
        assert_response :success
        assert_select ".fineprint", text: /Created/
        assert_select ".fineprint", text: /Previously edited/, count: 0
        assert_select "a#subnav-diff", count: 0

        get wiki_page_version_path(@wiki_page.versions.last)
        assert_response :success
        assert_select ".fineprint", text: /Edited.*Previously edited/m
        assert_select "a#subnav-diff"
      end
    end

    context "the Revert to link" do
      should "only be shown to users who can edit the wiki page" do
        version = @wiki_page.versions.second
        as(@builder) { @wiki_page.update!(is_locked: true) }

        get_auth wiki_page_version_path(version), @user
        assert_response :success
        assert_select "a[data-method=put]", text: "Revert to", count: 0

        get_auth wiki_page_version_path(version), @builder
        assert_response :success
        assert_select "a[data-method=put][href='#{revert_wiki_page_path(@wiki_page.id, version_id: version.id)}']", text: "Revert to"
      end
    end

    context "diff action" do
      should "render" do
        get diff_wiki_page_versions_path, params: { thispage: @wiki_page.versions.first.id, otherpage: @wiki_page.versions.last.id }

        assert_response :success
        assert_select "h1", text: "supreme"
        assert_select ".diff-body ins", text: /blah/
      end

      should "show the other names when all of them were removed" do
        as(@builder) { @wiki_page.update!(other_names: []) }

        get diff_wiki_page_versions_path, params: { thispage: @wiki_page.versions.last.id }
        assert_response :success
        assert_select ".wiki-other-names-diff-list .removed", text: "not_this"
      end

      should "compare with the previous version if only one version to diff is selected" do
        get diff_wiki_page_versions_path, params: { thispage: @wiki_page.versions.last.id }

        assert_response :success
        assert_select ".fineprint a.user", text: @user.pretty_name
        assert_select ".fineprint a.user", text: @builder.pretty_name
        assert_select ".diff-body"
      end

      should "return the first version of a page in the API" do
        version = as(@user) { create(:wiki_page) }.versions.sole

        get diff_wiki_page_versions_path(thispage: version.id, format: :json)
        assert_response :success
        assert_equal(version.id, response.parsed_body.first["id"])

        get diff_wiki_page_versions_path(thispage: version.id, format: :xml)
        assert_response :success
        assert_equal(version.id.to_s, response.parsed_body.at("id").text)
      end

      should "show changes to the other names when the body didn't change" do
        as(create(:user)) { @wiki_page.update!(other_names: ["new_name"]) }
        get diff_wiki_page_versions_path, params: { thispage: @wiki_page.versions.last.id }

        assert_response :success
        assert_select "em", text: "No changes to body."
        assert_select ".added", text: "new_name"
        assert_select ".diff-body", count: 0
      end

      should "say there's nothing to compare if the only version selected is the first one" do
        get diff_wiki_page_versions_path, params: { thispage: @wiki_page.versions.first.id }

        assert_response :success
        assert_select "em", text: "No versions to compare!"
      end

      should "compare with the previous version if the first version to diff is blank" do
        get diff_wiki_page_versions_path, params: { thispage: "", otherpage: @wiki_page.versions.last.id }

        assert_response :success
        assert_select ".fineprint a.user", text: @builder.pretty_name
      end

      should "fail if no version is selected" do
        get diff_wiki_page_versions_path
        assert_redirected_to wiki_pages_path
      end

      should "return 400 for version IDs that are arrays or hashes" do
        id = @wiki_page.versions.first.id

        get diff_wiki_page_versions_path(thispage: id, otherpage: [id])
        assert_response 400

        get diff_wiki_page_versions_path(thispage: { a: id }, otherpage: id)
        assert_response 400

        get diff_wiki_page_versions_path(thispage: [id])
        assert_response 400
      end
    end
  end
end
