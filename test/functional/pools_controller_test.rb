require "test_helper"

class PoolsControllerTest < ActionDispatch::IntegrationTest
  context "The pools controller" do
    setup do
      @user = create(:user, created_at: 1.month.ago)
      @mod = create(:moderator_user, created_at: 1.month.ago)

      as(@user) do
        @post = create(:post)
        @pool = create(:pool, name: "Beautiful Smile", description: "[[touhou]]")
      end
    end

    context "index action" do
      should "list all pools" do
        get pools_path
        assert_response :success
        assert_select "tbody a[href='#{pool_path(@pool)}']", text: "Beautiful Smile"
      end

      should "only list deleted pools when searching for them" do
        as(@user) { @pool.update!(is_deleted: true) }

        get pools_path
        assert_response :success
        assert_select "#pool-#{@pool.id}", count: 0

        get pools_path(search: { is_deleted: "true" })
        assert_response :success
        assert_select "#pool-#{@pool.id}", count: 1
      end

      should "include deleted pools in the API" do
        as(@user) { @pool.update!(is_deleted: true) }

        get pools_path(format: :json)
        assert_response :success
        assert_equal([@pool.id], response.parsed_body.pluck("id"))
      end

      should "not treat % and _ as wildcards in name searches" do
        percent = as(@user) { create(:pool, name: "100% Orange") }
        as(@user) { create(:pool, name: "100 Percent") }
        underscore = as(@user) { create(:pool, name: "a_b_c") }
        as(@user) { create(:pool, name: "axb_c") }

        get pools_path(search: { name_contains: "100%" }), as: :json
        assert_equal([percent.id], response.parsed_body.pluck("id"))

        get pools_path(search: { name_contains: "a_b" }), as: :json
        assert_equal([underscore.id], response.parsed_body.pluck("id"))
      end

      should "accept numbers too large for the column in the _gt, _gteq, _lt, _lteq, _eq, and _not_eq params" do
        get pools_path(format: :json, search: { id_gt: "99999999999999999999" })
        assert_response :success
        assert_equal([], response.parsed_body)

        get pools_path(format: :json, search: { id_eq: "99999999999999999999" })
        assert_response :success
        assert_equal([], response.parsed_body)

        get pools_path(format: :json, search: { id_lteq: "-99999999999999999999" })
        assert_response :success
        assert_equal([], response.parsed_body)

        get pools_path(format: :json, search: { id_lt: "99999999999999999999" })
        assert_response :success
        assert_equal([@pool.id], response.parsed_body.pluck("id"))

        get pools_path(format: :json, search: { id_gteq: "-99999999999999999999" })
        assert_response :success
        assert_equal([@pool.id], response.parsed_body.pluck("id"))

        get pools_path(format: :json, search: { id_not_eq: "99999999999999999999" })
        assert_response :success
        assert_equal([@pool.id], response.parsed_body.pluck("id"))
      end

      should "link to the last page of pools with more than one page" do
        user = create(:user, per_page: 2)
        posts = create_list(:post, 3)
        short_pool = as(@user) { create(:pool, post_ids: posts.first(2).pluck(:id)) }
        as(@user) { @pool.update!(post_ids: posts.pluck(:id)) }

        get_auth pools_path, user
        assert_response :success
        assert_select "tbody a.last-page[href='#{pool_path(@pool, page: 2)}']", text: "page 2"
        assert_select "#pool-#{short_pool.id} a.last-page", count: 0
      end

      should "only link to pages that exist in the listing" do
        as(@user) { create(:pool, category: "series") }

        get pools_path(limit: 1)

        assert_response :success
        assert_equal(["2"], css_select(".paginator a.paginator-page").map { |link| link.text.strip }.uniq)
      end

      should "render for a sitemap" do
        get pools_path(format: :sitemap)

        assert_response :success
        assert_equal(Pool.count, response.parsed_body.css("urlset url loc").size)
      end

      should respond_to_search(name_contains: "eautiful").with { @pool }
      should respond_to_search(name_contains: "beautiful smile").with { @pool }
      should respond_to_search(name_contains: "smiling beauty").with { [] }
      should respond_to_search(name_matches: "eautiful").with { [] }
      should respond_to_search(name_matches: "beautiful smile").with { @pool }
      should respond_to_search(name_matches: "smiling beauty").with { @pool }
      should respond_to_search(linked_to: "touhou").with { @pool }
      should respond_to_search(not_linked_to: "touhou").with { [] }

      should "redirect a quick search for a pool's exact name to the pool" do
        get pools_path(search: { name_contains: "beautiful smile" }, redirect: true)
        assert_redirected_to pool_path(@pool)
      end

      should "not redirect a quick search that only matches part of a pool's name" do
        get pools_path(search: { name_contains: "beautiful" }, redirect: true)

        assert_response :success
        assert_select "#pool-#{@pool.id}"
      end

      should "redirect other searches with one result to the pool" do
        get pools_path(search: { linked_to: "touhou" }, redirect: true)
        assert_redirected_to pool_path(@pool)
      end

      context "with several pools" do
        setup do
          as(@user) { @collection = create(:pool, name: "The Collection", category: "collection") }
        end

        should respond_to_search(category: "collection").with { @collection }
        should respond_to_search(category: "series").with { @pool }
        should respond_to_search(category: "foo").with { [] }
        should respond_to_search(category: "Series").with { @pool }
        should respond_to_search(category: "series,collection").with { [@collection, @pool] }
        should respond_to_search(order: "name").with { [@pool, @collection] }

        should "order pools by creation date" do
          as(@user) { @pool.update!(updated_at: 1.hour.from_now) }

          get pools_path(search: { order: "created_at" }), as: :json
          assert_equal([@collection.id, @pool.id], response.parsed_body.pluck("id"))
        end

        should "order pools by post count" do
          as(@user) { @pool.update!(post_ids: [@post.id]) }

          get pools_path(search: { order: "post_count" }), as: :json
          assert_equal([@pool.id, @collection.id], response.parsed_body.pluck("id"))
        end
      end
    end

    context "show action" do
      should "show the pool's name and description" do
        get pool_path(@pool)

        assert_response :success
        assert_select "h1", text: /Beautiful Smile/
        assert_select "#description a[href='#{wiki_page_path("touhou")}']", text: "touhou"
      end

      should "redirect /pool/show/:id to the pool" do
        get "/pool/show/#{@pool.id}"
        assert_redirected_to pool_path(@pool)
      end
    end

    context "gallery action" do
      should "render" do
        pool = as(@user) { create(:pool, name: "test_series", category: "series", post_ids: [create(:post).id]) }
        get gallery_pools_path

        assert_response :success
        assert_select "a[href='#{pool_path(pool)}']", text: "test series"
      end

      should "only list series pools by default" do
        collection = as(@user) { create(:pool, category: "collection") }

        get gallery_pools_path, as: :json
        assert_response :success
        assert_equal([@pool.id], response.parsed_body.pluck("id"))

        get gallery_pools_path(search: { category: "collection" }), as: :json
        assert_equal([collection.id], response.parsed_body.pluck("id"))
      end

      should "return 406 for a .js request" do
        get gallery_pools_path(format: :js)
        assert_response 406
      end

      should "use the first visible post as the cover" do
        missing = create(:post)
        as(@user) { @pool.update!(category: "series", post_ids: [missing.id, @post.id]) }
        missing.destroy!

        get gallery_pools_path
        assert_response :success
        assert_select "article#post_#{@post.id} a[href='#{pool_path(@pool)}']"
      end

      should "hide deleted pools unless they are searched for" do
        deleted_pool = as(@mod) { create(:pool, post_ids: [@post.id], is_deleted: true) }

        get gallery_pools_path
        assert_response :success
        assert_select "a[href=?]", pool_path(deleted_pool), 0

        get gallery_pools_path(search: { is_deleted: "true" })
        assert_response :success
        assert_select "a[href=?]", pool_path(deleted_pool)
        assert_select ".inactive", "(deleted)"
      end
    end

    context "new action" do
      should "render" do
        get_auth new_pool_path, @user

        assert_response :success
        assert_select "input[name='pool[name]']"
      end

      should "not show the help notice if its wiki page is deleted" do
        as(@user) { create(:wiki_page, title: "help:pool_notice", body: "Read the pool rules.", is_deleted: true) }

        get_auth new_pool_path, @user

        assert_response :success
        assert_select ".prose", text: /Read the pool rules/, count: 0
      end
    end

    context "create action" do
      should "return an error for a post ID that isn't a whole number" do
        post = create(:post)

        assert_no_difference("Pool.count") do
          post_auth pools_path, @user, params: { pool: { name: "xyz", post_ids: ["#{post.id}abc"] }}, as: :json
        end

        assert_response 422
      end

      should "return an error for a post that doesn't exist" do
        assert_no_difference("Pool.count") do
          post_auth pools_path, @user, params: { pool: { name: "xyz", post_ids: [0] }}, as: :json
        end

        assert_response 422
        assert_equal(["Can't add posts that don't exist: 0"], response.parsed_body.dig("errors", "base"))
      end

      should "return an error for a blank post ID" do
        assert_no_difference("Pool.count") do
          post_auth pools_path, @user, params: { pool: { name: "xyz", post_ids: [""] }}, as: :json
        end

        assert_response 422
        assert_equal(["must only contain post IDs"], response.parsed_body.dig("errors", "post_ids"))
      end

      should "return an error for a missing name" do
        assert_no_difference("Pool.count") do
          post_auth pools_path, @user, params: { pool: { description: "abc" }}, as: :json
        end

        assert_response 422
      end

      should "create a pool" do
        post_auth pools_path, @user, params: { pool: { name: "xxx", description: "abc" }}

        assert_redirected_to Pool.last
        assert_equal(true, Pool.exists?(name: "xxx", description: "abc"))
        assert_equal("Pool created", flash[:notice])
      end

      should "show the form again when the name is invalid" do
        post_auth pools_path, @user, params: { pool: { name: "_", description: "my long description", category: "series", post_ids_string: @post.id.to_s }}

        assert_select "textarea[name='pool[description]']", text: /my long description/
        assert_select "textarea[name='pool[post_ids_string]']", text: /#{@post.id}/
      end

      should "save a null description as blank" do
        post_auth pools_path(format: :json), create(:user), params: { pool: { name: "foo", category: "series", description: nil }}, as: :json

        assert_response 201
        assert_equal("", Pool.last.description)
      end
    end

    context "edit action" do
      should "render" do
        get_auth edit_pool_path(@pool), @user

        assert_response :success
        assert_select "input[name='pool[name]'][value='#{@pool.pretty_name}']"
        assert_select "textarea[name='pool[description]']", text: @pool.description
      end
    end

    context "update action" do
      should "update a pool" do
        put_auth pool_path(@pool), @user, params: { pool: { name: "xyz", post_ids: [@post.id] }}

        assert_redirected_to @pool
        assert_equal("xyz", @pool.reload.name)
        assert_equal([@post.id], @pool.post_ids)
        assert_equal("Pool updated", flash[:notice])
      end

      should "show an error when saving the pool order fails" do
        put_auth pool_path(@pool), @user, params: { pool: { post_ids_string: (1..Pool::MAX_POST_COUNT.succ).to_a.join(" ") }, format: "js" }

        assert_js_notice(:error, "Post ids can't have more than 25000 posts")
        assert_equal([], @pool.reload.post_ids)
      end

      should "keep posts added after the pool was loaded" do
        stale_pool = Pool.find(@pool.id)
        Pool.stubs(:find).with(@pool.id.to_s).returns(stale_pool)
        as(@mod) { @pool.add!(@post) }

        put_auth pool_path(@pool), @user, params: { pool: { name: "xyz" }}

        assert_redirected_to @pool
        assert_equal([@post.id], @pool.reload.post_ids)
        assert_equal([@post.id], @pool.versions.last.post_ids)
        assert_equal([], @pool.versions.last.removed_post_ids)
      end

      should "allow members to edit, reorder, and remove posts from a deleted pool" do
        post2 = as(@user) { create(:post) }
        as(@mod) { @pool.update!(post_ids: [@post.id, post2.id]) }
        as(@mod) { @pool.update!(is_deleted: true) }

        put_auth pool_path(@pool), @user, params: { pool: { name: "xyz", post_ids: [post2.id, @post.id] }}
        assert_redirected_to @pool
        assert_equal("xyz", @pool.reload.name)
        assert_equal([post2.id, @post.id], @pool.post_ids)

        put_auth pool_path(@pool), @user, params: { pool: { post_ids: [post2.id] }}
        assert_redirected_to @pool
        assert_equal([post2.id], @pool.reload.post_ids)
        assert_equal(true, @pool.is_deleted?)
      end

      should "not allow builders to add posts to a deleted pool" do
        as(@mod) { @pool.update!(is_deleted: true) }
        put_auth pool_path(@pool), create(:builder_user), params: { pool: { post_ids: [@post.id] }, format: "json" }

        assert_response 422
        assert_equal(["You can't add posts to a deleted pool"], response.parsed_body.dig("errors", "base"))
        assert_equal([], @pool.reload.post_ids)
      end

      should "not allow members to add posts to a pool that was deleted after it was loaded" do
        stale_pool = Pool.find(@pool.id)
        Pool.stubs(:find).with(@pool.id.to_s).returns(stale_pool)
        as(@mod) { @pool.update!(is_deleted: true) }

        put_auth pool_path(@pool), @user, params: { pool: { post_ids: [@post.id] }, format: "json" }

        assert_response 422
        assert_equal([], @pool.reload.post_ids)
      end

      should "not allow banned users to update a deleted pool" do
        as(@mod) { @pool.update!(is_deleted: true) }
        put_auth pool_path(@pool), create(:banned_user), params: { pool: { name: "xyz" }}

        assert_response 403
        assert_equal("Beautiful_Smile", @pool.reload.name)
      end

      should "not allow members to undelete a pool by updating it" do
        as(@mod) { @pool.update!(is_deleted: true) }
        put_auth pool_path(@pool), @user, params: { pool: { is_deleted: false }}

        assert_response 403
        assert_equal(true, @pool.reload.is_deleted?)
      end

      should "not allow updating unpermitted attributes" do
        put_auth pool_path(@pool), @user, params: { pool: { is_deleted: true, post_count: -42 }}

        assert_response 403
        assert_equal(false, @pool.reload.is_deleted?)
        assert_equal(0, @pool.post_count)
      end

      should "rate limit edits by level and experience" do
        put_auth pool_path(@pool), @mod, params: { pool: { description: "aaa" }}
        assert_rate_limit("pools:write", per_minute: 8, burst: 120)

        put_auth pool_path(@pool), create(:builder_user), params: { pool: { description: "bbb" }}
        assert_rate_limit("pools:write", per_minute: 4, burst: 60)

        put_auth pool_path(@pool), @user, params: { pool: { description: "ccc" }}
        assert_rate_limit("pools:write", per_minute: 2.0 / 3, burst: 10)

        travel(25.hours)
        put_auth pool_path(@pool), @user, params: { pool: { description: "ddd" }}
        assert_rate_limit("pools:write", per_minute: 2, burst: 30)
      end

      should "show the edit form again when a pool's name is blank" do
        pool = as(@user) { create(:pool, name: "foo") }
        put_auth pool_path(pool), @user, params: { pool: { name: "" }}

        assert_select "input[name='pool[name]']"
        assert_equal("foo", pool.reload.name)
      end

      should "accept a post list separated by spaces, commas, or lines" do
        post2 = create(:post)
        post3 = create(:post)
        put_auth pool_path(@pool, format: :json), @user, params: { pool: { post_ids_string: "#{post3.id}, #{post2.id}\r\n#{@post.id}" }}

        assert_response 204
        assert_equal([post3.id, post2.id, @post.id], @pool.reload.post_ids)
      end

      should "save a pool's description and posts as empty and still show its pages" do
        pool = as(@user) { create(:pool, description: "foo", post_ids: [create(:post).id]) }
        put_auth pool_path(pool, format: :json), @user, params: { pool: { description: nil, post_ids: nil }}, as: :json

        assert_response :success
        assert_equal("", pool.reload.description)
        assert_equal([], pool.post_ids)

        get pool_path(pool)
        assert_response :success

        get pool_path(pool, format: :json)
        assert_response :success

        get edit_pool_path(pool)
        assert_response :success

        get pool_versions_path(search: { pool_id: pool.id })
        assert_response :success

        get diff_pool_version_path(pool.versions.last)
        assert_response :success
      end
    end

    context "destroy action" do
      should "soft delete a pool" do
        delete_auth pool_path(@pool), @mod

        assert_redirected_to @pool
        assert_equal(true, @pool.reload.is_deleted?)
        assert_equal("Pool deleted", flash[:notice])
      end

      should "keep posts added after the pool was loaded" do
        stale_pool = Pool.find(@pool.id)
        Pool.stubs(:find).with(@pool.id.to_s).returns(stale_pool)
        as(@user) { @pool.update!(post_ids: [@post.id]) }

        delete_auth pool_path(@pool), @mod

        assert_equal(true, @pool.reload.is_deleted?)
        assert_equal([@post.id], @pool.versions.last.post_ids)
        assert_equal([], @pool.versions.last.removed_post_ids)
      end

      should "not allow members to delete a pool" do
        delete_auth pool_path(@pool), @user

        assert_response 403
        assert_equal(false, @pool.reload.is_deleted?)
      end

      should "not allow banned builders to delete a pool" do
        @banned_builder = create(:banned_user, level: User::Levels::BUILDER)
        delete_auth pool_path(@pool), @banned_builder

        assert_response 403
        assert_equal(false, @pool.reload.is_deleted?)
      end
    end

    context "undelete action" do
      should "restore a pool" do
        @pool = as(@mod) { create(:pool, is_deleted: true) }
        post_auth undelete_pool_path(@pool), @mod

        assert_redirected_to @pool
        assert_equal(false, @pool.reload.is_deleted?)
        assert_equal("Pool undeleted", flash[:notice])
        assert_equal(["pool_undelete", @mod, @pool], ModAction.last.values_at(:category, :creator, :subject))
      end

      should "not restore posts removed after the pool was loaded" do
        @pool = as(@mod) { create(:pool, post_ids: [@post.id], is_deleted: true) }
        stale_pool = Pool.find(@pool.id)
        Pool.stubs(:find).with(@pool.id.to_s).returns(stale_pool)
        as(create(:moderator_user)) { @pool.update!(post_ids: []) }

        post_auth undelete_pool_path(@pool), @mod

        assert_equal(false, @pool.reload.is_deleted?)
        assert_equal([], @pool.versions.last.post_ids)
        assert_equal([], @pool.versions.last.added_post_ids)
      end

      should "not allow members to undelete a pool" do
        @pool = as(@mod) { create(:pool, is_deleted: true) }
        post_auth undelete_pool_path(@pool), @user

        assert_response 403
        assert_equal(true, @pool.reload.is_deleted?)
      end

      should "not allow banned builders to undelete a pool" do
        @pool = as(@mod) { create(:pool, is_deleted: true) }
        @banned_builder = create(:banned_user, level: User::Levels::BUILDER)
        post_auth undelete_pool_path(@pool), @banned_builder

        assert_response 403
        assert_equal(true, @pool.reload.is_deleted?)
      end
    end

    context "revert action" do
      setup do
        @post2 = as(@user) { create(:post) }
        @pool = as(@user) { create(:pool, post_ids: [@post.id]) }
        as(@mod) { @pool.update!(post_ids: [@post.id, @post2.id]) }
      end

      should "revert to a previous version" do
        put_auth revert_pool_path(@pool), @mod, params: { version_id: @pool.versions.first.id }

        assert_redirected_to @pool
        assert_equal([@post.id], @pool.reload.post_ids)
        assert_equal("Pool reverted", flash[:notice])
      end

      should "restore the category of the previous version" do
        as(@mod) { @pool.update!(category: "collection") }
        put_auth revert_pool_path(@pool), @mod, params: { version_id: @pool.versions.first.id }

        assert_redirected_to @pool
        assert_equal("series", @pool.reload.category)
      end

      should "keep the category when reverting to a version without one" do
        version = @pool.versions.first
        version.update!(category: nil)
        as(@mod) { @pool.update!(category: "collection") }
        put_auth revert_pool_path(@pool), @mod, params: { version_id: version.id }

        assert_redirected_to @pool
        assert_equal([@post.id], @pool.reload.post_ids)
        assert_equal("collection", @pool.category)
      end

      should "allow reverting to a version that has too many links" do
        description = (0..Pool::MAX_LINKS).map { |i| "[[tag_#{i}]]" }.join(" ")
        pool = build(:pool, description: description)
        as(@user) { pool.save!(validate: false) }
        as(@mod) { pool.update!(description: "vandalized") }

        put_auth revert_pool_path(pool), @mod, params: { version_id: pool.versions.min_by(&:id).id }

        assert_redirected_to pool
        assert_equal(description, pool.reload.description)
      end

      should "record a change saved after the pool was loaded in the new version" do
        version = @pool.versions.first
        stale_pool = Pool.find(@pool.id)
        Pool.stubs(:find).with(@pool.id.to_s).returns(stale_pool)
        as(@user) { @pool.update!(is_deleted: true) }

        put_auth revert_pool_path(@pool), @mod, params: { version_id: version.id }

        assert_redirected_to @pool
        assert_equal([@post.id], @pool.reload.post_ids)
        assert_equal(true, @pool.versions.last.is_deleted)
      end

      should "allow members to revert a deleted pool" do
        as(@mod) { @pool.update!(is_deleted: true) }
        put_auth revert_pool_path(@pool), @user, params: { version_id: @pool.versions.first.id }

        assert_redirected_to @pool
        assert_equal([@post.id], @pool.reload.post_ids)
        assert_equal(true, @pool.is_deleted?)
      end

      should "not add posts back when reverting a deleted pool" do
        version = @pool.versions.last
        as(create(:moderator_user)) { @pool.update!(post_ids: [@post.id], is_deleted: true) }
        put_auth revert_pool_path(@pool), @user, params: { version_id: version.id, format: "json" }

        assert_response 422
        assert_equal([@post.id], @pool.reload.post_ids)
      end

      should "show an error if the old version contains an expunged post" do
        post = create(:post_with_file)
        as(create(:moderator_user)) { @pool.update!(post_ids: [@post.id, post.id]) }
        version = @pool.versions.last
        as(create(:admin_user)) { post.expunge! }

        put_auth revert_pool_path(@pool), @mod, params: { version_id: version.id, format: "json" }

        assert_response 422
        assert_equal(["Can't add posts that don't exist: #{post.id}"], response.parsed_body.dig("errors", "base"))
        assert_equal([@post.id], @pool.reload.post_ids)
      end

      should "show an error if the old name is taken" do
        version = @pool.versions.first
        as(@mod) { @pool.update!(name: "new_name") }
        as(@user) { create(:pool, name: version.name) }

        put_auth revert_pool_path(@pool), @mod, params: { version_id: version.id }
        assert_response :success
        assert_match(/Name has already been taken/, response.body)
        assert_equal("new_name", @pool.reload.name)

        put_auth revert_pool_path(@pool), @mod, params: { version_id: version.id, format: :js }
        assert_match(/Notice\.error\(.*Name has already been taken/, response.body)

        put_auth revert_pool_path(@pool), @mod, params: { version_id: version.id, format: :json }
        assert_response 422
      end

      should "not allow reverting to a previous version of another pool" do
        @pool2 = as(@user) { create(:pool) }
        put_auth revert_pool_path(@pool), @user, params: { version_id: @pool2.versions.first.id }

        assert_response 404
        assert_not_equal(@pool.reload.name, @pool2.name)
        assert_nil(flash[:notice])
      end

      should "return 400 for a version_id param that is an array or hash" do
        put_auth revert_pool_path(@pool), @user, params: { version_id: [@pool.versions.first.id] }
        assert_response 400

        put_auth revert_pool_path(@pool), @user, params: { version_id: { a: @pool.versions.first.id }}
        assert_response 400
      end
    end
  end
end
