require "test_helper"

class NotesControllerTest < ActionDispatch::IntegrationTest
  context "The notes controller" do
    setup do
      @user = create(:user)
      @note = as(@user) { create(:note, body: "000") }
    end

    context "new action" do
      should "render for a logged-in user" do
        get_auth new_note_path(note: { post_id: @note.post_id }, format: :js), @user, xhr: true
        assert_response :success
      end

      should "not allow anonymous users" do
        get new_note_path(note: { post_id: @note.post_id }, format: :js), xhr: true
        assert_response 403
      end

      should "not allow creating notes on a banned post" do
        banned_post = create(:post, is_banned: true)
        get_auth new_note_path(note: { post_id: banned_post.id }, format: :js), @user, xhr: true
        assert_response 403
      end

      should "render the HTML form" do
        get_auth new_note_path(note: { post_id: @note.post_id }), @user
        assert_response :success
        assert_select "form#new_note"
        assert_select ".image-container[data-id='#{@note.post_id}'] img[src='#{as(@user) { @note.post.file_url_for(@user) }}']"
        assert_select "svg.note-position-preview", count: 0
      end

      should "not show the post on the HTML form for a post that can't have notes" do
        video_post = create(:post, file_ext: "mp4")
        get_auth new_note_path(note: { post_id: video_post.id }), @user

        assert_response :success
        assert_select ".image-container", count: 0
      end

      should "render the HTML form without a post id" do
        get_auth new_note_path, @user
        assert_response :success
        assert_select "form#new_note"
        assert_select "input[name='note[is_active]']", count: 0
        assert_select "#subnav-history", count: 0
        assert_select ".image-container", count: 0
      end

      should "not render the HTML form for anonymous users" do
        get new_note_path(note: { post_id: @note.post_id })
        assert_response 403
      end

      should "not render the HTML form for banned users" do
        get_auth new_note_path(note: { post_id: @note.post_id }), create(:banned_user)
        assert_response 403
      end

      should "not allow an array post id" do
        get_auth new_note_path(note: { post_id: [@note.post_id] }), @user
        assert_response 403
      end

      should "return an error for a malformed note param" do
        get_auth new_note_path(note: "abc"), @user
        assert_response 400
      end
    end

    context "edit action" do
      should "render" do
        get_auth edit_note_path(@note), @user
        assert_response :success
        assert_select "form#edit_note_#{@note.id} textarea", text: "000"
      end

      should "show the note's box over the post's image" do
        as(@user) { @note.update!(x: 10, y: 20, width: 30, height: 40) }
        get_auth edit_note_path(@note), @user

        assert_select ".image-container[data-tags='#{@note.post.tag_string}']" do
          assert_select "img[src='#{as(@user) { @note.post.file_url_for(@user) }}']"
          assert_select "svg.note-position-preview[viewBox='0 0 #{@note.post.image_width} #{@note.post.image_height}'] rect[x='10'][y='20'][width='30'][height='40']"
        end
        assert_select "#blacklist-box"
      end

      should "not show the post's image to users who can't see the post" do
        @note.post.update!(rating: "e")
        get_auth edit_note_path(@note), create(:user, enable_safe_mode: true)

        assert_response :success
        assert_select ".image-container", text: /Disable safe mode to view it/
        assert_select ".image-container img", count: 0
        assert_select "svg.note-position-preview", count: 0
      end

      should "not show the post's image to users below the post's level" do
        Post.any_instance.stubs(:levelblocked?).returns(true)
        get_auth edit_note_path(@note), @user

        assert_response :success
        assert_select ".image-container", text: /You need a gold account to see this image/
        assert_select ".image-container img", count: 0
        assert_select "svg.note-position-preview", count: 0
      end

      should "link to the note's post and history in the subnav" do
        get_auth edit_note_path(@note), @user
        assert_select "a#subnav-post[href='#{post_path(@note.post, anchor: "note-#{@note.id}")}']"
        assert_select "a#subnav-history[href='#{note_versions_path(search: { note_id: @note.id })}']"
      end

      should "show the deleted toggle switched off for an active note" do
        get_auth edit_note_path(@note), @user
        assert_select "form#edit_note_#{@note.id} input[type=hidden][name='note[is_active]'][value=true]"
        assert_select "form#edit_note_#{@note.id} input[type=checkbox][name='note[is_active]'][value=false]"
        assert_select "input[type=checkbox][name='note[is_active]'][checked]", count: 0
      end

      should "show the deleted toggle switched on for a deleted note" do
        as(@user) { @note.update!(is_active: false) }
        get_auth edit_note_path(@note), @user
        assert_response :success
        assert_select "input[type=checkbox][name='note[is_active]'][checked]"
      end

      should "render for HEAD and JSON requests" do
        method_authenticated(:head, edit_note_path(@note), @user)
        assert_response :success

        get_auth edit_note_path(@note, format: :json), @user
        assert_response :success
        assert_equal(@note.id, response.parsed_body["id"])
      end

      should "not allow anonymous users" do
        get edit_note_path(@note)
        assert_response 403
      end

      should "not allow banned users" do
        get_auth edit_note_path(@note), create(:banned_user)
        assert_response 403
      end

      should "not allow editing notes on a banned post" do
        @note.post.update!(is_banned: true)
        get_auth edit_note_path(@note), @user
        assert_response 403
      end
    end

    context "index action" do
      setup do
        as(@user) do
          @post_note = create(:note, post: build(:post, tag_string: "touhou"))
          @deleted_note = create(:note, is_active: false)
        end
      end

      should "list the notes" do
        get notes_path

        assert_response :success
        assert_select "td", text: "000"
      end

      should "show edit links to members" do
        get_auth notes_path, @user
        assert_response :success
        assert_select "a[href='#{edit_note_path(@note)}']", text: "Edit"
        assert_select "a[href='#{edit_note_path(@deleted_note)}']", text: "Edit"
      end

      should "not show edit links to anonymous users" do
        get notes_path
        assert_response :success
        assert_select "a[href='#{edit_note_path(@note)}']", count: 0
      end

      should "not return more than 200 notes per page in HTML, or 1000 in the API" do
        Note.insert_all!(Array.new(200) { @note.attributes.except("id") }) # rubocop:disable Rails/SkipsModelValidations

        get notes_path(limit: 1000), as: :json
        assert_response :success
        assert_operator(response.parsed_body.size, :>, 200)

        get notes_path(limit: 1000)
        assert_response :success
        assert_select "tbody tr", count: 200
      end

      should respond_to_search.with { [@deleted_note, @post_note, @note] }
      should respond_to_search(body_matches: "000").with { @note }
      should respond_to_search(is_active: "true").with { [@post_note, @note] }

      should respond_to_search(post_id: -> { @post_note.post_id }).with { @post_note }
      should respond_to_search(post_tags_match: "touhou").with { @post_note }
    end

    context "show action" do
      should "render" do
        get note_path(@note), params: { format: "json" }
        assert_response :success
        assert_equal(@note.id, response.parsed_body["id"])
        assert_equal("000", response.parsed_body["body"])
      end
    end

    context "create action" do
      should "return an error for a position or post ID that isn't a whole number" do
        post = create(:post)

        assert_no_difference("Note.count") do
          post_auth notes_path, @user, params: { note: { x: "1e3", y: 0, width: 10, height: 10, body: "abc", post_id: post.id }}, as: :json
          assert_response 422

          post_auth notes_path, @user, params: { note: { x: 0, y: 0, width: 10, height: 10, body: "abc", post_id: "#{post.id}abc" }}, as: :json
          assert_response 422
        end
      end

      should "return an error for a missing body" do
        assert_no_difference("Note.count") do
          post_auth notes_path, @user, params: { note: { x: 0, y: 0, width: 10, height: 10, post_id: create(:post).id }}, as: :json
        end

        assert_response 422
      end

      should "create a note" do
        assert_difference("Note.count", 1) do
          post = create(:post)
          post_auth notes_path, @user, params: { note: { x: 0, y: 0, width: 10, height: 10, body: "abc", post_id: post.id, html_id: "x1" }, format: :json }

          assert_response :success
          assert_equal(1, post.notes.count)
          assert_equal(post.notes.first.id, response.parsed_body["id"])
          assert_equal("x1", response.parsed_body["html_id"])
        end
      end

      should "create a note from the HTML form" do
        post = create(:post)
        post_auth notes_path, @user, params: { note: { x: 0, y: 0, width: 10, height: 10, body: "abc", post_id: post.id }}

        note = post.notes.last
        assert_redirected_to note
        assert_equal("abc", note.body)
      end

      should "rerender the HTML form for an invalid note" do
        post = create(:post)
        post_auth notes_path, @user, params: { note: { x: 5, y: 6, width: 10, height: 10, body: "", post_id: post.id }}

        assert_response :success
        assert_select "form#new_note" do
          assert_select "input[name='note[post_id]'][value='#{post.id}']"
          assert_select "input[name='note[x]'][value='5']"
          assert_select "input[name='note[y]'][value='6']"
        end
        assert_match(/Body can't be blank/, response.body)
        assert_equal(0, post.notes.count)
      end

      should "show an error and keep the text when the post doesn't exist" do
        get_auth new_note_path(note: { post_id: 999_999_999 }), create(:user)
        assert_response :success

        post notes_path, params: { note: { post_id: 999_999_999, x: 10, y: 10, width: 100, height: 100, body: "my translation" }}

        assert_response :success
        assert_match(/Post must exist/, response.body)
        assert_select "input[name='note[post_id]'][value='999999999']"
        assert_select "textarea[name='note[body]']", text: "my translation"
      end

      should "return an error for a body with HTML that can't be parsed" do
        assert_no_difference("Note.count") do
          note = { x: 0, y: 0, width: 10, height: 10, body: "<b>" * 41, post_id: @note.post_id }
          post_auth notes_path, @user, params: { note: note, format: "json" }

          assert_response 422
          assert_equal(["Body HTML is nested too deeply"], response.parsed_body["reasons"])
        end
      end

      should "return an error if the post's notes are too long in total" do
        stub_const(Note, :MAX_NOTES_LENGTH_PER_POST, 100) do
          note = { x: 0, y: 0, width: 10, height: 10, body: "x" * 101, post_id: create(:post).id }
          post_auth notes_path, @user, params: { note: note, format: "json" }

          assert_response 422
          assert_equal(["Post can't have more than 100 characters of notes in total"], response.parsed_body["reasons"])
        end
      end

      should "return an error for a missing position" do
        post = create(:post)
        post_auth notes_path, @user, params: { note: { x: "", y: "", width: "", height: "", body: "abc", post_id: post.id }, format: :json }

        assert_response 422
        assert_equal(0, post.notes.count)
      end

      should "return an error for a null field" do
        post = create(:post)

        post_auth notes_path(format: :json), @user, params: { note: { x: nil, y: 10, width: 20, height: 20, body: "foo", post_id: post.id }}, as: :json
        assert_response 422
        assert_equal(["X can't be blank"], response.parsed_body["reasons"])

        post_auth notes_path(format: :json), @user, params: { note: { x: 10, y: nil, width: 20, height: 20, body: "foo", post_id: post.id }}, as: :json
        assert_response 422
        assert_equal(["Y can't be blank"], response.parsed_body["reasons"])

        post_auth notes_path(format: :json), @user, params: { note: { x: 10, y: 10, width: nil, height: 20, body: "foo", post_id: post.id }}, as: :json
        assert_response 422
        assert_equal(["Width can't be blank"], response.parsed_body["reasons"])

        post_auth notes_path(format: :json), @user, params: { note: { x: 10, y: 10, width: 20, height: nil, body: "foo", post_id: post.id }}, as: :json
        assert_response 422
        assert_equal(["Height can't be blank"], response.parsed_body["reasons"])

        post_auth notes_path(format: :json), @user, params: { note: { x: 10, y: 10, width: 20, height: 20, body: nil, post_id: post.id }}, as: :json
        assert_response 422
        assert_equal(["Body can't be blank"], response.parsed_body["reasons"])

        assert_equal(0, post.notes.count)
      end

      should "return an error for a post that's missing or doesn't exist" do
        user = create(:user)

        assert_no_difference("Note.count") do
          post_auth notes_path(format: :json), user, params: { note: { x: 0, y: 0, width: 10, height: 10, body: "abc", post_id: 0 }}
          assert_response 422
          assert_equal(["Post must exist"], response.parsed_body["reasons"])

          post_auth notes_path(format: :json), user, params: { note: { x: 0, y: 0, width: 10, height: 10, body: "abc" }}
          assert_response 422
          assert_equal(["Post must exist"], response.parsed_body["reasons"])
        end
      end

      should "not create a note on a banned post" do
        post = create(:post, is_banned: true)
        post_auth notes_path, @user, params: { note: { x: 0, y: 0, width: 10, height: 10, body: "abc", post_id: post.id }, format: :json }

        assert_response 403
        assert_equal(0, post.notes.count)
      end

      should "not create a note on a post that cannot have notes" do
        post = create(:post, file_ext: "webm")
        post_auth notes_path, @user, params: { note: { x: 0, y: 0, width: 10, height: 10, body: "abc", post_id: post.id }, format: :json }

        assert_response 422
        assert_equal(0, post.notes.count)
      end

      should "not allow banned users to create notes" do
        post = create(:post)
        post_auth notes_path, create(:banned_user), params: { note: { x: 0, y: 0, width: 10, height: 10, body: "abc", post_id: post.id }, format: :json }

        assert_response 403
        assert_equal(0, post.notes.count)
      end

      should "rate limit notes on different posts by level and experience" do
        post_auth notes_path, create(:builder_user), params: { note: { x: 0, y: 0, width: 10, height: 10, body: "abc", post_id: create(:post).id }}
        assert_rate_limit("notes:write", per_minute: 12, burst: 60)

        post_auth notes_path, @user, params: { note: { x: 0, y: 0, width: 10, height: 10, body: "abc", post_id: create(:post).id }}
        assert_rate_limit("notes:write", per_minute: 2.0 / 3, burst: 10)

        travel(25.hours)
        post_auth notes_path, @user, params: { note: { x: 0, y: 0, width: 10, height: 10, body: "abc", post_id: create(:post).id }}
        assert_rate_limit("notes:write", per_minute: 2, burst: 30)
      end

      should "rate limit more notes on the same post by level and experience" do
        builder = create(:builder_user)
        post = create(:post)

        2.times { post_auth notes_path, builder, params: { note: { x: 0, y: 0, width: 10, height: 10, body: "abc", post_id: post.id }} }
        assert_rate_limit("notes:write:post-#{post.id}", per_minute: 12, burst: 80)

        2.times { post_auth notes_path, @user, params: { note: { x: 0, y: 0, width: 10, height: 10, body: "abc", post_id: post.id }} }
        assert_rate_limit("notes:write:post-#{post.id}", per_minute: 1, burst: 30)

        travel(25.hours)
        2.times { post_auth notes_path, @user, params: { note: { x: 0, y: 0, width: 10, height: 10, body: "abc", post_id: post.id }} }
        assert_rate_limit("notes:write:post-#{post.id}", per_minute: 4, burst: 60)
      end

      should "rate limit invalid notes separately" do
        post_auth notes_path, @user, params: { note: { x: 0, y: 0, width: 10, height: 10, body: "", post_id: create(:post).id }}
        assert_rate_limit("notes:write:invalid", per_minute: 300, burst: 5)
      end

      should "rate limit notes with invalid HTML like valid notes" do
        post_auth notes_path, @user, params: { note: { x: 0, y: 0, width: 10, height: 10, body: "<b>" * 41, post_id: create(:post).id }}, as: :json

        assert_response 422
        assert_rate_limit("notes:write", per_minute: 2.0 / 3, burst: 10)
      end
    end

    context "update action" do
      should "update a note" do
        put_auth note_path(@note), @user, params: { note: { body: "xyz" }}
        assert_redirected_to edit_note_path(@note)
        assert_equal("xyz", @note.reload.body)
      end

      should "delete a note when the deleted toggle is switched on" do
        put_auth note_path(@note), @user, params: { note: { body: "000", is_active: "false" }}
        assert_redirected_to edit_note_path(@note)
        assert_equal(false, @note.reload.is_active?)
      end

      should "undelete a note when the deleted toggle is switched off" do
        as(@user) { @note.update!(is_active: false) }
        put_auth note_path(@note), @user, params: { note: { body: "000", is_active: "true" }}
        assert_redirected_to edit_note_path(@note)
        assert_equal(true, @note.reload.is_active?)
      end

      should "rerender the HTML form for an invalid note" do
        put_auth note_path(@note), @user, params: { note: { body: "", x: 7 }}

        assert_response :success
        assert_select "form#edit_note_#{@note.id} input[name='note[x]'][value='7']"
        assert_match(/Body can't be blank/, response.body)
        assert_equal("000", @note.reload.body)
      end

      should "not update a note on a banned post" do
        @note.post.update!(is_banned: true)
        put_auth note_path(@note), @user, params: { note: { body: "xyz" }, format: :json }

        assert_response 403
        assert_equal("000", @note.reload.body)
      end

      should "not allow changing the post id to another post" do
        @other = create(:post)
        put_auth note_path(@note), @user, params: { format: "json", id: @note.id, note: { post_id: @other.id }}
        assert_response 403
        assert_not_equal(@other.id, @note.reload.post_id)
      end

      should "not allow banned users to update notes" do
        put_auth note_path(@note), create(:banned_user), params: { note: { body: "xyz" }}

        assert_response 403
        assert_equal("000", @note.reload.body)
      end

      should "delete a note" do
        put_auth note_path(@note), @user, params: { note: { is_active: false }}
        assert_redirected_to edit_note_path(@note)
        assert_equal(false, @note.reload.is_active?)
      end

      should "undelete a note" do
        as(@user) { @note.update!(is_active: false) }
        put_auth note_path(@note), @user, params: { note: { is_active: true }}
        assert_redirected_to edit_note_path(@note)
        assert_equal(true, @note.reload.is_active?)
      end

      should "return an error for a blank is_active" do
        put_auth note_path(@note), @user, params: { note: { is_active: "" }, format: :json }
        assert_response 422
        assert_equal(true, @note.reload.is_active?)
      end

      should "return an error for a null is_active" do
        note = as(@user) { create(:note) }
        put_auth note_path(note, format: :json), @user, params: { note: { is_active: nil }}, as: :json

        assert_response 422
        assert_equal(["Is active is not included in the list"], response.parsed_body["reasons"])
        assert_equal(true, note.reload.is_active)
      end

      should "return an error for a null field and keep the note's position" do
        note = as(@user) { create(:note, x: 10, y: 11, width: 20, height: 21, body: "foo") }

        put_auth note_path(note, format: :json), @user, params: { note: { x: nil }}, as: :json
        assert_response 422
        assert_equal(["X can't be blank"], response.parsed_body["reasons"])

        put_auth note_path(note, format: :json), @user, params: { note: { y: nil }}, as: :json
        assert_response 422
        assert_equal(["Y can't be blank"], response.parsed_body["reasons"])

        put_auth note_path(note, format: :json), @user, params: { note: { width: nil }}, as: :json
        assert_response 422
        assert_equal(["Width can't be blank"], response.parsed_body["reasons"])

        put_auth note_path(note, format: :json), @user, params: { note: { height: nil }}, as: :json
        assert_response 422
        assert_equal(["Height can't be blank"], response.parsed_body["reasons"])

        put_auth note_path(note, format: :json), @user, params: { note: { body: nil }}, as: :json
        assert_response 422
        assert_equal(["Body can't be blank"], response.parsed_body["reasons"])

        assert_equal([10, 11, 20, 21, "foo"], note.reload.values_at(:x, :y, :width, :height, :body))
      end

      should "rate limit repeated edits to the same note separately" do
        editor = create(:user)

        put_auth note_path(@note), editor, params: { note: { body: "111" }}
        assert_rate_limit("notes:write", per_minute: 2.0 / 3, burst: 10)

        put_auth note_path(@note), editor, params: { note: { body: "222" }}
        assert_rate_limit("notes:write:note-#{@note.id}", per_minute: 12, burst: 80)
      end
    end

    context "destroy action" do
      should "destroy a note" do
        delete_auth note_path(@note), @user
        assert_redirected_to @note
        assert_equal(false, @note.reload.is_active?)
      end

      should "not allow banned users to delete notes" do
        delete_auth note_path(@note), create(:banned_user)

        assert_response 403
        assert_equal(true, @note.reload.is_active?)
      end
    end

    context "revert action" do
      setup do
        as(@user) do
          travel(1.day) do
            @note.update(body: "111")
          end
          travel(2.days) do
            @note.update(body: "222")
          end
        end
      end

      should "revert to a previous version" do
        put_auth revert_note_path(@note), @user, params: { version_id: @note.versions.first.id }
        assert_redirected_to post_path(@note.post, anchor: "note-#{@note.id}")
        assert_equal("000", @note.reload.body)
      end

      should "undelete the note when reverting to a version before it was deleted" do
        travel(3.days) do
          as(@user) { @note.update!(is_active: false) }
        end

        put_auth revert_note_path(@note), @user, params: { version_id: @note.versions.first.id }
        assert_redirected_to post_path(@note.post, anchor: "note-#{@note.id}")
        assert_equal(true, @note.reload.is_active?)
        assert_equal("000", @note.body)
      end

      should "mark the post as having notes again when its only note is undeleted" do
        post = as(@user) { create(:post) }
        note = as(@user) { create(:note, post: post) }
        travel(2.hours)
        as(create(:user)) { note.update!(is_active: false) }

        get posts_path(tags: "has:notes id:#{post.id}"), as: :json
        assert_equal([], response.parsed_body.pluck("id"))

        put_auth revert_note_path(note), @user, params: { version_id: note.versions.first.id }

        assert_equal(true, note.reload.is_active)
        assert_not_nil(post.reload.last_noted_at)

        get posts_path(tags: "has:notes id:#{post.id}"), as: :json
        assert_equal([post.id], response.parsed_body.pluck("id"))
      end

      should "show the unclosed tags if the old version has unclosed HTML tags" do
        version = @note.versions.first
        version.update_columns(body: "<b>x") # rubocop:disable Rails/SkipsModelValidations
        put_auth revert_note_path(@note), @user, params: { version_id: version.id }, xhr: true

        assert_response :success
        assert_includes(response.body, "Body has unclosed or mismatched HTML tags: b")
        assert_equal("222", @note.reload.body)
      end

      should "show an error if the old version is invalid" do
        version = @note.versions.first
        version.update_columns(body: "x" * 5001)

        put_auth revert_note_path(@note), @user, params: { version_id: version.id }
        assert_redirected_to post_path(@note.post, anchor: "note-#{@note.id}")
        assert_match(/Body is too long/, flash[:notice])
        assert_equal("222", @note.reload.body)

        put_auth revert_note_path(@note), @user, params: { version_id: version.id, format: :js }
        assert_match(/Notice\.error\(.*Body is too long/, response.body)

        put_auth revert_note_path(@note), @user, params: { version_id: version.id, format: :json }
        assert_response 422
      end

      should "not allow reverting to a previous version of another note" do
        as(@user) do
          @note2 = create(:note, body: "note 2")
        end
        put_auth revert_note_path(@note), @user, params: { version_id: @note2.versions.first.id }
        assert_not_equal(@note.reload.body, @note2.body)
        assert_response :missing
      end

      should "return 400 for a version_id param that is an array or hash" do
        put_auth revert_note_path(@note), @user, params: { version_id: [@note.versions.first.id] }
        assert_response 400

        put_auth revert_note_path(@note), @user, params: { version_id: { a: @note.versions.first.id }}
        assert_response 400
      end
    end

    context "preview action" do
      should "not work for a logged out user" do
        note = { x: 0, y: 0, width: 10, height: 10, body: "test", post_id: @note.post_id }
        post preview_notes_path, params: { note: note, format: "json" }

        assert_response 403
      end

      should "work for a POST method" do
        note = { x: 0, y: 0, width: 10, height: 10, body: '<p>test</p> <script>alert("owned")</script>', post_id: @note.post_id }
        post_auth preview_notes_path, @user, params: { note: note, format: "json" }

        assert_response :success
        assert_equal("<p>test</p> ", response.parsed_body["sanitized_body"])
      end

      should "convert newlines in the body to line breaks" do
        note = { x: 0, y: 0, width: 10, height: 10, body: "foo\nbar", post_id: @note.post_id }
        post_auth preview_notes_path, @user, params: { note: note, format: "json" }

        assert_response :success
        assert_equal("foo<br>bar", response.parsed_body["sanitized_body"])
      end

      should "work for a GET method" do
        note = { x: 0, y: 0, width: 10, height: 10, body: '<p>test</p> <script>alert("owned")</script>', post_id: @note.post_id }
        get_auth preview_notes_path, @user, params: { note: note, format: "json" }

        assert_response :success
        assert_equal("<p>test</p> ", response.parsed_body["sanitized_body"])
      end

      should "not show the validation error on the next page after a HEAD request" do
        note = { x: 0, y: 0, width: 10, height: 10, body: "", post_id: @note.post_id }
        method_authenticated(:head, preview_notes_path(note: note), @user)
        assert_response 406

        get notes_path
        assert_response :success
        assert_select "#notice", text: /Body can't be blank/, count: 0
      end

      should "return an error for a body with HTML that can't be parsed" do
        note = { x: 0, y: 0, width: 10, height: 10, body: "<b>" * 41, post_id: @note.post_id }
        post_auth preview_notes_path, @user, params: { note: note, format: "json" }

        assert_response 422
        assert_equal(["Body HTML is nested too deeply"], response.parsed_body["reasons"])
      end

      should "allow previewing a note with unclosed HTML tags, because old notes can have them" do
        note = { x: 0, y: 0, width: 10, height: 10, body: "<b>x", post_id: @note.post_id }
        post_auth preview_notes_path, @user, params: { note: note, format: "json" }

        assert_response :success
        assert_equal("<b>x</b>", response.parsed_body["sanitized_body"])
      end

      should "allow previewing a note when the post is at the limits for notes" do
        stub_const(Note, :MAX_NOTES_PER_POST, 1) do
          stub_const(Note, :MAX_NOTES_LENGTH_PER_POST, @note.body.size) do
            note = { x: 0, y: 0, width: 10, height: 10, body: @note.body, post_id: @note.post_id }
            post_auth preview_notes_path, @user, params: { note: note, format: "json" }

            assert_response :success
          end
        end
      end

      should "return an error for HTML with too many tags" do
        note = { x: 0, y: 0, width: 10, height: 10, body: "<i>x</i>" * 251, post_id: @note.post_id }
        post_auth preview_notes_path, @user, params: { note: note, format: "json" }

        assert_response 422
        assert_equal(["Body HTML has too many tags (max: 250). Check for unclosed tags"], response.parsed_body["reasons"])
      end

      should "reject oversized bodies before sanitizing" do
        note = { x: 0, y: 0, width: 10, height: 10, body: "x" * 10_000, post_id: @note.post_id }
        post_auth preview_notes_path, @user, params: { note: note, format: "json" }

        assert_response 422
      end

      should "be rate limited" do
        Danbooru.config.stubs(:rate_limits_enabled?).returns(true)
        create(:rate_limit, action: "notes:preview", key: @user.cache_key, limited: true)

        note = { x: 0, y: 0, width: 10, height: 10, body: "test", post_id: @note.post_id }
        post_auth preview_notes_path, @user, params: { note: note, format: "json" }

        assert_response 429
      end

      should "return an error for a post that doesn't exist" do
        post_auth preview_notes_path(format: :json), create(:user), params: { note: { x: 0, y: 0, width: 10, height: 10, body: "abc", post_id: 0 }}

        assert_response 422
        assert_equal(["Post must exist"], response.parsed_body["reasons"])
      end
    end
  end
end
