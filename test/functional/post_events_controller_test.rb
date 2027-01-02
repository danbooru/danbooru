require "test_helper"

class PostEventsControllerTest < ActionDispatch::IntegrationTest
  context "The post events controller" do
    context "index action" do
      setup do
        @user = create(:user)
        @post = create(:pending_post, uploader: @user, created_at: 1.hour.ago)

        @approval = create(:post_approval, post: @post)
        @flag = create(:post_flag, post: @post, creator: @user, is_deletion: true)
        @post.update!(is_deleted: true)
        @appeal = create(:post_appeal, post: @post, creator: @user)
        @disapproval = create(:post_disapproval, post: @post, user: @user)
        @replacement = create(:post_replacement, post: @post, creator: @user)

        create(:mod_action, category: :post_delete, description: "deleted post ##{@post.id}", subject: @post)
        create(:mod_action, category: :post_undelete, description: "undeleted post ##{@post.id}", subject: @post)
        create(:mod_action, category: :post_ban, description: "banned post ##{@post.id}", subject: @post)
        create(:mod_action, category: :post_unban, description: "unbanned post ##{@post.id}", subject: @post)
        create(:mod_action, category: :post_move_favorites, description: "moved favorites from post ##{@post.id} to post #1234", subject: @post)
        create(:mod_action, category: :post_regenerate, description: "regenerated post ##{@post.id}", subject: @post)
        create(:mod_action, category: :post_regenerate_iqdb, description: "regenerated IQDB for post ##{@post.id}", subject: @post)
        create(:mod_action, category: :post_note_lock_create, description: "locked notes for post ##{@post.id}", subject: @post)
        create(:mod_action, category: :post_note_lock_delete, description: "unlocked notes for post ##{@post.id}", subject: @post)
        create(:mod_action, category: :post_rating_lock_create, description: "locked rating for post ##{@post.id}", subject: @post)
        create(:mod_action, category: :post_rating_lock_delete, description: "unlocked ratineg for post ##{@post.id}", subject: @post)
      end

      should "return 422 for a category param that isn't a string" do
        get post_events_path, params: { search: { category: ["Approval"] }}, as: :json
        assert_response 422
        assert_equal("category must be a string", response.parsed_body["message"])
      end

      should "render for a global listing" do
        get post_events_path

        assert_response :success
        assert_select "h1", text: "Events"
        assert_select "#c-post-events a[href='#{post_path(@post)}']"
        assert_select "input[name='search[creator_name]']"
        assert_select ".category-column a", text: "Move Favorites"
      end

      should "not show the old md5 of a replacement on a post the user can't see" do
        @hidden_replacement = create(:post_replacement)
        @hidden_replacement.post.update!(is_banned: true)
        @hidden_replacement.update!(old_file_size: nil, old_media_asset: nil)
        get post_post_events_path(@hidden_replacement.post_id)

        assert_response :success
        assert_no_match(@hidden_replacement.old_md5, response.body)
      end

      should "render for a single post listing" do
        get post_post_events_path(@post.id)

        assert_response :success
        assert_select "h1", text: "Events: post ##{@post.id}"
        assert_select "#c-post-events form", count: 0
      end

      should "keep showing only the post's events after removing blank search params" do
        create(:post_flag)

        get post_post_events_path(@post.id, format: :json, search: { category: "" })
        assert_response :redirect

        follow_redirect!
        assert_response :success
        assert_includes(response.parsed_body.pluck("model_type"), "PostFlag")
        assert_equal([@post.id], response.parsed_body.pluck("post_id").uniq)
      end

      should "show reasons that are only a period" do
        @flag.update!(reason: ".")
        @appeal.update!(reason: ".")
        @disapproval.update!(reason: "poor_quality", message: ".")
        get post_post_events_path(@post.id)

        assert_response :success
        text = response.parsed_body.text.squish
        assert_includes(text, "was flagged (.).")
        assert_includes(text, "was appealed by #{@user.name} (.).")
        assert_includes(text, "was disapproved (poor quality: .).")
      end

      should "render for a json response" do
        get post_events_path, as: :json

        assert_response :success
        assert_includes(response.parsed_body.pluck("post_id"), @post.id)
      end

      should "allow searching by category" do
        get post_events_path(search: { category: "Upload" }), as: :json
        assert_equal([["Post", @post.id]], response.parsed_body.pluck("model_type", "model_id"))

        get post_events_path(search: { category: "Flag" }), as: :json
        assert_equal([["PostFlag", @flag.id]], response.parsed_body.pluck("model_type", "model_id"))

        get post_events_path(search: { category: "Delete" }), as: :json
        assert_equal([["ModAction", ModAction.post_delete.first.id]], response.parsed_body.pluck("model_type", "model_id"))

        get post_events_path(search: { category: "move favorites" }), as: :json
        assert_equal([["ModAction", ModAction.post_move_favorites.first.id]], response.parsed_body.pluck("model_type", "model_id"))
      end

      should respond_to_search(category: "Blah").with { [] }

      should "order events by date" do
        get post_events_path(search: { order: "event_at_asc" }), as: :json
        dates = response.parsed_body.pluck("event_at")

        assert_equal(["Post", @post.id], response.parsed_body.first.values_at("model_type", "model_id"))
        assert_equal(dates.sort, dates)
      end

      context "for a moderator" do
        should "show who flagged and disapproved posts" do
          get_auth post_events_path, create(:mod_user)

          assert_response :success
          assert_select ".prose", text: /post ##{@post.id} was disapproved by #{@user.pretty_name}/
          assert_select ".prose", text: /post ##{@post.id} was flagged by #{@user.pretty_name}/
        end

        should "allow searching flags by creator" do
          get_auth post_events_path(search: { creator_name: @user.name }), create(:mod_user), as: :json

          assert_response :success
          assert_equal(5, response.parsed_body.size)
          assert_equal(@flag.creator_id, response.parsed_body.find { |event| event["model_type"] == "PostFlag" }["creator_id"])
          assert_equal(@disapproval.user_id, response.parsed_body.find { |event| event["model_type"] == "PostDisapproval" }["creator_id"])
        end

        should "include the creator_id in the API" do
          get_auth post_events_path, create(:mod_user), as: :json

          assert_response :success
          assert_equal(@flag.creator_id, response.parsed_body.find { |event| event["model_type"] == "PostFlag" }["creator_id"])
        end
      end

      context "for a non-moderator" do
        should "not allow searching flags by creator" do
          get post_events_path(search: { creator_name: @user.name }), as: :json

          assert_response :success
          assert_equal(3, response.parsed_body.size)
          assert_nil(response.parsed_body.find { |event| event["model_type"] == "PostFlag" })
          assert_nil(response.parsed_body.find { |event| event["model_type"] == "PostDisapproval" })
        end

        should "not include the creator_id in the API" do
          get post_events_path, as: :json

          assert_response :success
          assert_nil(response.parsed_body.find { |event| event["model_type"] == "PostFlag" }["creator_id"])
        end
      end

      context "for the description of an event" do
        should "describe each moderator action" do
          mod_action = ModAction.post_rating_lock_delete.first
          get post_post_events_path(@post, limit: 100)

          assert_response :success
          assert_select "td.event-column", text: "post ##{@post.id} was rating unlocked by #{mod_action.creator.name}."
          assert_select "td.event-column", text: "post ##{@post.id} was deleted by #{ModAction.post_delete.first.creator.name}."
          assert_select "td.event-column", text: "#{ModAction.post_move_favorites.first.creator.name} moved favorites from post ##{@post.id} to post #1234."
        end

        should "show the reason for an appeal if there is one" do
          @appeal.update!(reason: "it's fine.")
          get post_events_path(search: { category: "Appeal" })
          assert_equal(["post ##{@post.id} was appealed by #{@user.name} (it's fine)."], event_descriptions)

          @appeal.update!(reason: "")
          get post_events_path(search: { category: "Appeal" })
          assert_equal(["post ##{@post.id} was appealed by #{@user.name}."], event_descriptions)
        end

        should "show the flagger to moderators, but not to other users" do
          @flag.update!(reason: "bad quality.")

          get_auth post_events_path(search: { category: "Flag" }), create(:moderator_user)
          assert_equal(["post ##{@post.id} was flagged by #{@user.name} (bad quality)."], event_descriptions)
          assert_select "td.user-column a", text: @user.name
          assert_select "td.control-column a", text: "User history"

          get_auth post_events_path(search: { category: "Flag" }), create(:user)
          assert_equal(["post ##{@post.id} was flagged (bad quality)."], event_descriptions)
          assert_select "td.user-column", text: /hidden/
          assert_select "td.control-column a", text: "User history", count: 0
          assert_select "tbody a", text: @user.name, count: 0
        end

        should "show the disapprover to moderators, but not to other users" do
          @disapproval.update!(reason: "poor_quality", message: "bad anatomy.")

          get_auth post_events_path(search: { category: "Disapproval" }), create(:moderator_user)
          assert_equal(["post ##{@post.id} was disapproved by #{@user.name} (poor quality: bad anatomy)."], event_descriptions)

          get_auth post_events_path(search: { category: "Disapproval" }), create(:user)
          assert_equal(["post ##{@post.id} was disapproved (poor quality: bad anatomy)."], event_descriptions)
          assert_select "td.user-column", text: /hidden/
          assert_select "tbody a", text: @user.name, count: 0
        end

        should "leave out the message when a disapproval doesn't have one" do
          @disapproval.update!(reason: "disinterest", message: nil)

          get_auth post_events_path(search: { category: "Disapproval" }), create(:moderator_user)
          assert_equal(["post ##{@post.id} was disapproved by #{@user.name} (disinterest)."], event_descriptions)

          get_auth post_events_path(search: { category: "Disapproval" }), create(:user)
          assert_equal(["post ##{@post.id} was disapproved (disinterest)."], event_descriptions)
        end
      end

      context "for a replacement" do
        should "link to the old and new sources and files" do
          @replacement.update!(original_url: "https://example.com/old.jpg", replacement_url: "https://example.com/new.jpg")
          get post_events_path(search: { category: "Replacement" })

          assert_response :success
          assert_select "td.event-column a[href='https://example.com/old.jpg']"
          assert_select "td.event-column a[href='https://example.com/new.jpg']"
          assert_select "td.event-column a[href='#{media_asset_path(@replacement.old_media_asset)}']"
          assert_select "td.event-column a[href='#{media_asset_path(@replacement.media_asset)}']"
        end

        should "show the start and end of sources that aren't links" do
          @replacement.update!(original_url: "Some Artist's Very Long Book Title, page 27", replacement_url: "Another Artist's Even Longer Book Title, page 28")
          get post_events_path(search: { category: "Replacement" })

          assert_response :success
          assert_select "td.event-column span[title=?]", @replacement.original_url, text: "Some Artist'... Title, page 27"
          assert_select "td.event-column span[title=?]", @replacement.replacement_url, text: "Another Arti... Title, page 28"
        end

        should "show the size and dimensions of files that have been removed" do
          @replacement.update!(
            old_media_asset: nil, old_file_size: 1.megabyte, old_file_ext: "png", old_image_width: 640, old_image_height: 480,
            media_asset: nil, file_size: 2.megabytes, file_ext: "jpg", image_width: 1280, image_height: 960,
          )
          get post_events_path(search: { category: "Replacement" })

          assert_response :success
          assert_match(/1 MB \.png \(640x480\) → 2 MB \.jpg \(1280x960\)/, event_descriptions.sole)
        end

        should "show the md5 of files whose size isn't known" do
          @replacement.update!(old_media_asset: nil, old_file_size: nil, media_asset: nil, file_size: nil)
          get post_events_path(search: { category: "Replacement" })

          assert_response :success
          assert_match(/#{@replacement.old_md5} → #{@replacement.md5}/, event_descriptions.sole)
        end

        should "say when nothing is known about the files" do
          @replacement.update!(old_media_asset: nil, old_file_size: nil, old_md5: nil, media_asset: nil, file_size: nil, md5: nil)
          get post_events_path(search: { category: "Replacement" })

          assert_response :success
          assert_match(/unknown file → unknown file/, event_descriptions.sole)
        end
      end

      should "return 400 for a post_id param that is an array or hash" do
        get post_events_path(post_id: [@post.id])
        assert_response 400

        get post_events_path(post_id: { a: @post.id })
        assert_response 400
      end

      should "search for a list of post IDs" do
        other_flag = create(:post_flag)
        create(:post_flag)

        get post_events_path(search: { post_id: "#{@post.id},#{other_flag.post_id}" }), as: :json
        assert_response :success
        assert_equal([@post.id, other_flag.post_id].sort, response.parsed_body.pluck("post_id").uniq.sort)
      end

      should "return 422 for a search[post_id] param that is an array or hash" do
        get post_events_path(search: { post_id: [@post.id] })
        assert_response 422

        get post_events_path(search: { post_id: { a: @post.id }})
        assert_response 422
      end
    end
  end

  def event_descriptions
    css_select("td.event-column").map { |td| td.text.squish }
  end
end
