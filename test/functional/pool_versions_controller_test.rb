require "test_helper"

class PoolVersionsControllerTest < ActionDispatch::IntegrationTest
  context "The pool versions controller" do
    setup do
      @user = create(:user)
    end

    context "index action" do
      should "return 422 for true/false params that aren't true or false" do
        get pool_versions_path, params: { search: { is_new: "abc" }}, as: :json
        assert_response 422
        assert_equal("is_new must be true or false", response.parsed_body["message"])
      end

      should "return 422 for a post_id param that isn't a string or integer" do
        get pool_versions_path, params: { search: { post_id: ["1"] }}, as: :json
        assert_response 422
        assert_equal("post_id must be an integer", response.parsed_body["message"])
      end

      should "return 422 for name and updater params that aren't strings" do
        get pool_versions_path, params: { search: { name_contains: ["a"] }}, as: :json
        assert_response 422
        assert_equal("name_contains must be a string", response.parsed_body["message"])

        get pool_versions_path, params: { search: { updater_name: ["a"] }}, as: :json
        assert_response 422
      end

      should "return nothing for an updater_name that doesn't exist" do
        as(@user) { create(:pool) }.versions.update_all(updater_id: nil) # rubocop:disable Rails/SkipsModelValidations

        get pool_versions_path, params: { search: { updater_name: "no_such_user" }}, as: :json
        assert_response :success
        assert_equal([], response.parsed_body)
      end

      should "return nothing for post IDs that are too large" do
        get pool_versions_path, params: { search: { post_id: "2147483648" }}, as: :json
        assert_response :success
        assert_equal([], response.parsed_body)

        get pool_versions_path, params: { search: { post_id: "99999999999999999999" }}, as: :json
        assert_response :success
        assert_equal([], response.parsed_body)
      end

      setup do
        @pool = as(@user) { create(:pool) }
        @user2 = create(:user)
        @user3 = create(:user)

        @posts = create_list(:post, 4)
        as(@user2) { @pool.update!(post_ids: @posts.first(2).pluck(:id)) }
        as(@user3) { @pool.update!(post_ids: @posts.pluck(:id)) }

        @versions = @pool.versions
      end

      should "list all versions" do
        get pool_versions_path
        assert_response :success
        assert_select "#pool-version-#{@versions[0].id}"
        assert_select "#pool-version-#{@versions[1].id}"
        assert_select "#pool-version-#{@versions[2].id}"
      end

      should "list all versions that match the search criteria" do
        get pool_versions_path, params: { search: { updater_id: @user2.id }}
        assert_response :success
        assert_select "#pool-version-#{@versions[0].id}", false
        assert_select "#pool-version-#{@versions[1].id}"
        assert_select "#pool-version-#{@versions[2].id}", false
      end

      should respond_to_search(post_id: -> { @posts[0].id }).with { @versions[1] }
      should respond_to_search(post_id: -> { @posts[3].id }).with { @versions[2] }
      should respond_to_search(updater_name: -> { @user2.name }).with { @versions[1] }
      should respond_to_search(updater: { name: -> { @user2.name }}).with { @versions[1] }
      should respond_to_search(is_new: "true").with { @versions[0] }
      should respond_to_search(is_new: "false").with { [@versions[2], @versions[1]] }

      should "search versions by name" do
        other_pool = as(@user) { create(:pool, name: "Beautiful Smile") }

        get pool_versions_path(search: { name_contains: "beautiful smi" }), as: :json
        assert_equal([other_pool.versions.sole.id], response.parsed_body.pluck("id"))

        get pool_versions_path(search: { name_contains: "*smile" }), as: :json
        assert_equal([other_pool.versions.sole.id], response.parsed_body.pluck("id"))
      end

      should "find the versions of a pool that added or removed a post" do
        pool = as(@user) { create(:pool, post_ids: [@posts[0].id, @posts[1].id]) }
        as(@user2) { pool.update!(post_ids: [@posts[1].id]) }
        as(@user3) { pool.update!(post_ids: [@posts[1].id, @posts[2].id]) }

        get pool_versions_path(search: { post_id: @posts[0].id, pool_id: pool.id }), as: :json
        assert_response :success
        assert_equal([[pool.id, 2], [pool.id, 1]], response.parsed_body.map { |version| version.values_at("pool_id", "version") })
      end

      should "order versions with the same update time by id" do
        @versions.update_all(updated_at: Time.zone.now) # rubocop:disable Rails/SkipsModelValidations

        get pool_versions_path, params: { search: { pool_id: @pool.id }}, as: :json
        assert_response :success
        assert_equal(@versions.ids.sort.reverse, response.parsed_body.pluck("id"))
      end

      should "show renamed pools and removed posts" do
        post = create(:post)
        as(@user) { @pool.update!(name: "new_name", post_ids: [@posts[0].id, @posts[1].id, @posts[3].id, post.id]) }
        version = @pool.versions.last

        get pool_versions_path
        assert_response :success
        assert_select "#pool-version-#{version.id} td.diff-body", text: /Rename:/
        assert_select "#pool-version-#{version.id} .diff-list ins a[href='#{post_path(post)}']", text: post.id.to_s
        assert_select "#pool-version-#{version.id} .diff-list del a[href='#{post_path(@posts[2])}']", text: @posts[2].id.to_s
        assert_select "#pool-version-#{@versions[2].id} td.diff-body", text: /Rename:/, count: 0
      end

      should "let members revert to a version when showing a single pool" do
        revert_link = "a[data-method=put][href='#{revert_pool_path(@pool, version_id: @versions[0].id)}']"

        get pool_versions_path(search: { pool_id: @pool.id })
        assert_response :success
        assert_select revert_link, count: 0

        get_auth pool_versions_path(search: { pool_id: @pool.id }), @user
        assert_response :success
        assert_select revert_link, text: "Revert to"
      end

      should "show reordered posts as a change" do
        as(@user) { @pool.update!(post_ids: @posts.pluck(:id).reverse) }
        version = @pool.versions.last

        get pool_versions_path, params: { search: { pool_id: @pool.id }}
        assert_response :success
        assert_select "#pool-version-#{version.id} .version-statuses", text: /Posts/
      end

      should "keep the other search params in the link to the updater's changes" do
        user = create(:user)
        as(user) { create(:pool, category: "series") }

        get pool_versions_path(search: { category: "series", updater: { name: user.name }})
        assert_response :success

        link = css_select("td.updated-column a").find { |a| a.text == "»" }
        query = Rack::Utils.parse_nested_query(URI.parse(link["href"]).query)
        assert_equal({ "category" => "series", "updater" => { "name" => user.name }, "updater_id" => user.id.to_s }, query["search"])
      end
    end

    context "when the archive service isn't configured" do
      should "return a 501 error" do
        PoolVersion.stubs(:enabled?).returns(false)
        get pool_versions_path

        assert_response 501
        assert_select "p", text: /This feature isn't available/
      end
    end

    context "search action" do
      should "keep the search params in the form" do
        get search_pool_versions_path(search: { updater_name: "foo", name_contains: "bar" })

        assert_response :success
        assert_select "form[action='#{pool_versions_path}']" do
          assert_select "input[name='search[updater_name]'][value=foo]"
          assert_select "input[name='search[name_contains]'][value=bar]"
        end
      end
    end

    context "diff action" do
      should "show the changes to the description" do
        pool = as(@user) { create(:pool, description: "old text") }
        as(create(:user)) { pool.update!(description: "new text") }

        get diff_pool_version_path(pool.versions.last)
        assert_response :success
        assert_select ".diff-body del", text: "old"
        assert_select ".diff-body ins", text: "new"
      end

      should "say when the description didn't change" do
        pool = as(@user) { create(:pool) }
        as(create(:user)) { pool.update!(name: "new name") }

        get diff_pool_version_path(pool.versions.last)
        assert_response :success
        assert_select "#a-diff p", text: "No changes to description."
        assert_select ".diff-body", count: 0
      end

      should "say when there is no earlier version" do
        pool = as(@user) { create(:pool) }

        get diff_pool_version_path(pool.versions.sole)
        assert_response :success
        assert_select "#a-diff p", text: "No versions to compare!"
      end

      should "show the removed description when the pool's description was set to null" do
        user = create(:user)
        pool = as(user) { create(:pool, description: "old text") }

        travel_to(2.hours.from_now) do
          put_auth pool_path(pool, format: :json), user, params: { pool: { description: nil }}, as: :json
          assert_response :success
        end

        assert_equal(["old text", ""], pool.versions.order(:id).map(&:description))

        get diff_pool_version_path(pool.versions.order(:id).last)
        assert_response :success
        assert_select ".diff-body del", text: /old text/
      end
    end
  end
end
