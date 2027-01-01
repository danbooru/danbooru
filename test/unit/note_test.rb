require "test_helper"

class NoteTest < ActiveSupport::TestCase
  context "In all cases" do
    setup do
      @user = create(:user)
      CurrentUser.user = @user
    end

    teardown do
      CurrentUser.user = nil
    end

    context "#merge_version" do
      setup do
        @post = create(:post)
        @note = create(:note, post: @post)
      end

      should "not increment version" do
        @note.update(x: 100)
        assert_equal(1, @note.versions.count)
        assert_equal(1, @note.versions.first.version)
      end
    end

    context "for a post that already has a note" do
      setup do
        @post = create(:post)
        @note = create(:note, post: @post)
      end

      context "when the note is deleted the post" do
        should "null out its last_noted_at_field" do
          assert_not_nil(@post.reload.last_noted_at)
          @note.update!(is_active: false)
          assert_nil(@post.reload.last_noted_at)
        end
      end
    end

    context "creating a note" do
      setup do
        @post = create(:post, image_width: 1000, image_height: 1000)
      end

      should "not validate if the note is outside the image" do
        @note = build(:note, x: 1001, y: 500, post: @post)
        @note.save
        assert_equal(["Note must be inside the image"], @note.errors.full_messages)
      end

      should "not validate if the note is larger than the image" do
        @note = build(:note, x: 500, y: 500, height: 501, width: 500, post: @post)
        @note.save
        assert_equal(["Note must be inside the image"], @note.errors.full_messages)
      end

      should "not validate if the note is wider than the image" do
        @note = build(:note, x: 500, y: 500, height: 500, width: 501, post: @post)
        assert_equal(false, @note.valid?)
        assert_equal(["Note must be inside the image"], @note.errors.full_messages)
      end

      should "not validate if the note has zero width" do
        @note = build(:note, x: 500, y: 500, width: 0, height: 100, post: @post)

        assert_equal(false, @note.valid?)
        assert_equal(["Width must be at least 10 pixels"], @note.errors.full_messages)
      end

      should "not validate if the note has zero height" do
        @note = build(:note, x: 500, y: 500, width: 100, height: 0, post: @post)

        assert_equal(false, @note.valid?)
        assert_equal(["Height must be at least 10 pixels"], @note.errors.full_messages)
      end

      should "not validate if the note is smaller than 10x10" do
        @note = build(:note, x: 500, y: 500, width: 9, height: 9, post: @post)

        assert_equal(false, @note.valid?)
        assert_equal(["Width must be at least 10 pixels", "Height must be at least 10 pixels"], @note.errors.full_messages)
      end

      should "validate if the note is 10x10" do
        @note = build(:note, x: 500, y: 500, width: 10, height: 10, post: @post)

        assert_equal(true, @note.valid?)
      end

      should "allow notes the size of the whole image on images smaller than 10x10" do
        small_post = create(:post, image_width: 5, image_height: 8)
        @note = build(:note, x: 0, y: 0, width: 5, height: 8, post: small_post)
        assert_equal(true, @note.valid?)

        @small_note = build(:note, x: 0, y: 0, width: 3, height: 4, post: small_post)
        assert_equal(false, @small_note.valid?)
        assert_equal(["Width must be at least 5 pixels", "Height must be at least 8 pixels"], @small_note.errors.full_messages)
      end

      should "not shrink the note below 10x10 when copying it to a smaller post" do
        @note = create(:note, x: 980, y: 980, width: 20, height: 20, post: @post)
        @small_post = create(:post, image_width: 100, image_height: 100)
        @note.copy_to(@small_post)

        assert_equal([[90, 90, 10, 10]], @small_post.notes.pluck(:x, :y, :width, :height))
      end

      should "not shrink the note below 10x10 when rescaling it" do
        @note = create(:note, x: 980, y: 980, width: 20, height: 20, post: @post)
        @post.update!(image_width: 100, image_height: 100)
        @note.rescale!(0.1, 0.1)

        assert_equal([90, 90, 10, 10], [@note.reload.x, @note.y, @note.width, @note.height])
      end

      should "not validate if the note has no position" do
        @note = build(:note, x: nil, y: nil, width: nil, height: nil, post: @post)

        assert_equal(false, @note.valid?)
        assert_equal(["X can't be blank", "Y can't be blank", "Width can't be blank", "Height can't be blank"], @note.errors.full_messages)
      end

      should "not validate if the body is blank" do
        @note = build(:note, body: "   ", post: @post)

        assert_equal(false, @note.valid?)
        assert_equal(["Body can't be blank"], @note.errors.full_messages)
      end

      should "not validate if the body's HTML is nested too deeply" do
        @note = build(:note, post: @post, body: "<b>" * 41)

        assert_equal(false, @note.save)
        assert_equal(["Body HTML is nested too deeply"], @note.errors.full_messages)
      end

      should "not validate if the body is nested too deeply after control characters are removed" do
        @note = build(:note, post: @post, body: "<\u0001b>" * 41)

        assert_equal(false, @note.save)
        assert_equal(["Body HTML is nested too deeply"], @note.errors.full_messages)
      end

      should "not validate if the body has an HTML element with too many attributes" do
        @note = build(:note, post: @post, body: "<b #{(1..401).map { |n| "a#{n}" }.join(" ")}>x</b>")

        assert_equal(false, @note.save)
        assert_equal(["Body HTML element has too many attributes"], @note.errors.full_messages)
      end

      should "not validate if the body has too many HTML tags" do
        @note = build(:note, post: @post, body: "<i>x</i>" * 251)

        assert_equal(false, @note.save)
        assert_equal(["Body HTML has too many tags (max: 250). Check for unclosed tags"], @note.errors.full_messages)
      end

      should "not validate if the body has unclosed HTML tags" do
        @note = build(:note, post: @post, body: "<p>x<p><b>y")

        assert_equal(false, @note.save)
        assert_equal(["Body has unclosed or mismatched HTML tags: b"], @note.errors.full_messages)
      end

      should "allow changing an old note that has unclosed HTML tags if the body isn't changed" do
        @note = build(:note, post: @post, body: "<b>x")
        @note.save!(validate: false)

        assert_equal(true, @note.update(x: 5))
        assert_equal(true, @note.update(is_active: false))
        assert_equal(true, @note.update(is_active: true))
        assert_equal(false, @note.update(body: "<b>y"))
      end

      should "allow moving or resubmitting an old note that has unclosed HTML tags and an unnormalized body" do
        @note = build(:note, post: @post, body: "<b>x")
        @note.save!(validate: false)
        Note.where(id: @note.id).update_all(["body = ?", "<b>x\ny "]) # rubocop:disable Rails/SkipsModelValidations
        @note = Note.find(@note.id)

        assert_equal(true, @note.update(x: 4))
        assert_equal(true, @note.update(x: 5, body: "<b>x\ny"))
        assert_equal("<b>x\r\ny", @note.reload.body)
      end

      should "allow copying an old note that has unclosed HTML tags" do
        @note = build(:note, post: @post, body: "<b>x")
        @note.save!(validate: false)
        @other_post = create(:post, image_width: 1000, image_height: 1000)

        assert_equal(true, @note.copy_to(@other_post).persisted?)
        assert_equal(["<b>x"], @other_post.notes.pluck(:body))
      end

      should "not validate if the post is a video" do
        @note = build(:note, post: create(:post, file_ext: "webm"))

        assert_equal(false, @note.valid?)
        assert_equal(["Post cannot have notes"], @note.errors.full_messages)
      end

      should "not validate if the post already has the maximum number of active notes" do
        stub_const(Note, :MAX_NOTES_PER_POST, 2) do
          create_list(:note, 2, post: @post)
          @note = build(:note, post: @post)

          assert_equal(false, @note.valid?)
          assert_equal(["Post can't have more than 2 notes"], @note.errors.full_messages)
        end
      end

      should "not count deleted notes towards the maximum" do
        stub_const(Note, :MAX_NOTES_PER_POST, 2) do
          create(:note, post: @post)
          create(:note, post: @post, is_active: false)

          assert_equal(true, build(:note, post: @post).valid?)
        end
      end

      should "not allow undeleting a note if the post already has the maximum number of active notes" do
        stub_const(Note, :MAX_NOTES_PER_POST, 2) do
          @deleted_note = create(:note, post: @post, is_active: false)
          create_list(:note, 2, post: @post)

          assert_equal(false, @deleted_note.update(is_active: true))
          assert_equal(["Post can't have more than 2 notes"], @deleted_note.errors.full_messages)
        end
      end

      should "allow editing an active note if the post is at the maximum number of active notes" do
        stub_const(Note, :MAX_NOTES_PER_POST, 2) do
          @note = create(:note, post: @post)
          create(:note, post: @post)

          assert_equal(true, @note.update(body: "edited"))
        end
      end

      should "not validate if the post's active notes are too long in total" do
        stub_const(Note, :MAX_NOTES_LENGTH_PER_POST, 100) do
          create(:note, post: @post, body: "x" * 60)
          create(:note, post: @post, body: "x" * 60, is_active: false)

          assert_equal(true, build(:note, post: @post, body: "x" * 40).valid?)

          @note = build(:note, post: @post, body: "x" * 41)
          assert_equal(false, @note.valid?)
          assert_equal(["Post can't have more than 100 characters of notes in total"], @note.errors.full_messages)
        end
      end

      should "not allow editing or undeleting a note if it would make the post's notes too long in total" do
        stub_const(Note, :MAX_NOTES_LENGTH_PER_POST, 100) do
          @note = create(:note, post: @post, body: "x" * 60)
          @deleted_note = create(:note, post: @post, body: "x" * 60, is_active: false)

          assert_equal(true, @note.update(body: "x" * 100))
          assert_equal(false, @note.update(body: "x" * 101))
          assert_equal(["Post can't have more than 100 characters of notes in total"], @note.errors.full_messages)

          assert_equal(false, @deleted_note.update(is_active: true))
          assert_equal(["Post can't have more than 100 characters of notes in total"], @deleted_note.errors.full_messages)
        end
      end

      should "create a version" do
        assert_difference("NoteVersion.count", 1) do
          travel(1.day) do
            @note = create(:note, post: @post)
          end
        end

        assert_equal(1, @note.versions.count)
        assert_equal(@note.body, @note.versions.first.body)
        assert_equal(1, @note.version)
        assert_equal(1, @note.versions.first.version)
        assert_equal(@user.id, @note.versions.first.updater_id)
      end

      should "update the post's last_noted_at field" do
        assert_nil(@post.last_noted_at)
        @note = create(:note, post: @post)
        @post.reload
        assert_not_nil(@post.last_noted_at)
      end
    end

    context "updating a note" do
      setup do
        @post = create(:post, image_width: 1000, image_height: 1000)
        @note = create(:note, post: @post)
        @note.stubs(:merge_version?).returns(false)
      end

      should "increment the updater's note_update_count" do
        @user.reload
        assert_difference("@user.note_update_count", 1) do
          @note.update(body: "zzz")
          @user.reload
        end
      end

      should "update the post's last_noted_at field" do
        assert_equal(@post.reload.last_noted_at.to_i, @note.updated_at.to_i)
        assert_changes("@post.reload.last_noted_at") { @note.update(x: 500) }
        assert_equal(@post.reload.last_noted_at.to_i, @note.reload.updated_at.to_i)
      end

      should "create a version" do
        assert_difference("NoteVersion.count", 1) do
          travel(1.day) do
            @note.update(body: "fafafa")
          end
        end
        assert_equal(2, @note.versions.count)
        assert_equal(2, @note.versions.last.version)
        assert_equal("fafafa", @note.versions.last.body)
        assert_equal(2, @note.version)
        assert_equal(@user.id, @note.versions.last.updater_id)
      end

      should "keep someone else's changes in the history when it's deleted from an old copy" do
        stale_note = Note.find(@note.id)

        as(create(:user)) { Note.find(@note.id).update!(x: 50, body: "new") }
        as(create(:user)) { stale_note.update!(is_active: false) }

        assert_equal([50, "new", false], @note.reload.then { [it.x, it.body, it.is_active] })
        assert_equal([50, "new", false], @note.versions.order(:id).last.then { [it.x, it.body, it.is_active] })
      end

      context "without making any changes" do
        should "not create a new version" do
          assert_no_difference("@note.versions.count") do
            @note.save
          end
        end
      end
    end

    context "searching for a note" do
      setup do
        @note = create(:note, body: "aaa")
      end

      context "where the body contains the string 'aaa'" do
        should "return a hit" do
          assert_search_equals(@note, body_matches: "aaa")
        end
      end

      context "where the body contains the string 'bbb'" do
        should "return no hits" do
          assert_search_equals([], body_matches: "bbb")
        end
      end
    end

    context "when validating notes" do
      should allow_value("a" * 5000).for(:body)

      should_not allow_value("").for(:body)
      should_not allow_value("   ").for(:body)
      should_not allow_value("\u200B").for(:body)
      should_not allow_value("a" * 5001).for(:body)

      should_not allow_values(nil, "no").for(:is_active).with_message("must be true or false")
    end

    context "#sanitized_body" do
      should "sanitize the HTML" do
        assert_equal("<b>x</b>", build(:note, body: "<b onclick=\"alert(1)\">x</b>").sanitized_body)
      end

      should "return the HTML as escaped text if it can't be parsed" do
        note = build(:note, body: "<script>alert(1)</script>\n#{"<b>" * 41}")

        assert_equal("&lt;script&gt;alert(1)&lt;/script&gt;<br>#{"&lt;b&gt;" * 41}", note.sanitized_body)
      end
    end

    context "during normalization" do
      should normalize_attribute(:body).from(" ").to("")
      should normalize_attribute(:body).from("  \u200B  ").to("")
      should normalize_attribute(:body).from(" foo ").to("foo")
      should normalize_attribute(:body).from("foo\tbar").to("foo bar")
      should normalize_attribute(:body).from("foo\nbar").to("foo\r\nbar")
      should normalize_attribute(:body).from("Pokémon".unicode_normalize(:nfd)).to("Pokémon".unicode_normalize(:nfc))
    end
  end
end
