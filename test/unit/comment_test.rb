require "test_helper"

class CommentTest < ActiveSupport::TestCase
  context "A comment" do
    context "that mentions a user" do
      setup do
        @post = create(:post)
      end

      context "added in an edit" do
        should "dmail the added user" do
          @user1 = create(:user)
          @user2 = create(:user)
          @comment = create(:comment, post_id: @post.id, body: "@#{@user1.name}")

          assert_no_difference("@user1.dmails.count") do
            assert_difference("@user2.dmails.count") do
              @comment.body = "@#{@user1.name} @#{@user2.name}"
              @comment.save
            end
          end
        end
      end

      context "whose name only changes case in an edit" do
        should "not create another dmail" do
          @user1 = create(:user, name: "bobby")
          @comment = create(:comment, post_id: @post.id, body: "hi @Bobby")
          assert_equal(1, @user1.dmails.count)

          @comment.update!(body: "hi @bobby")
          assert_equal(1, @user1.dmails.count)
        end
      end

      context "in a spoiler block" do
        should "keep the spoiler hidden in the dmail" do
          @user1 = create(:user, name: "bobby")
          create(:comment, post_id: @post.id, body: "[spoiler]\n@bobby he dies\n[/spoiler]")

          html = DText.parse_html(DText.new(@user1.dmails.last.body).format_text)
          assert_includes(html.css(".spoiler").text, "he dies")
          html.css(".spoiler").remove
          assert_not_includes(html.text, "he dies")
        end
      end

      context "in a quote block" do
        setup do
          @user2 = create(:user, created_at: 2.weeks.ago)
        end

        should "not create a dmail" do
          assert_difference("Dmail.count", 0) do
            create(:comment, post_id: @post.id, body: "[quote]@#{@user2.name}[/quote]")
          end

          assert_difference("Dmail.count", 0) do
            create(:comment, post_id: @post.id, body: "[quote]@#{@user2.name}[/quote] blah [quote]@#{@user2.name}[/quote]")
          end

          assert_difference("Dmail.count", 0) do
            create(:comment, post_id: @post.id, body: "[quote][quote]@#{@user2.name}[/quote][/quote]")
          end

          assert_difference("Dmail.count", 1) do
            create(:comment, post_id: @post.id, body: "[quote]@#{@user2.name}[/quote] @#{@user2.name}")
          end
        end
      end

      context "outside a quote block" do
        setup do
          @user2 = create(:user)
          @comment = build(:comment, post_id: @post.id, body: "Hey @#{@user2.name} check this out!")
        end

        should "create a dmail" do
          assert_difference("Dmail.count", 1) do
            @comment.save
          end

          dmail = Dmail.last
          assert_equal(<<~EOS.strip, dmail.body)
            @#{@comment.creator.name} mentioned you in comment ##{@comment.id} on post ##{@comment.post_id}. This is an excerpt from the message:

            [quote]
            Hey @#{@user2.name} check this out!
            [/quote]
          EOS
        end
      end

      should "leave out the excerpt if it includes an NSFW image" do
        user = create(:user)
        nsfw_post = create(:post, rating: "q")
        comment = create(:comment, post: @post, body: "!post ##{nsfw_post.id}\n\nhi @#{user.name}")

        assert_equal(<<~EOS.strip, user.dmails.last.body)
          @#{comment.creator.name} mentioned you in comment ##{comment.id} on post ##{comment.post_id}.
        EOS
      end

      should "dmail users mentioned with different capitalization" do
        user1 = create(:user, name: "foo_bar")
        user2 = create(:user, name: "Baz")

        assert_difference(["user1.dmails.count", "user2.dmails.count"], 1) do
          create(:comment, post: @post, body: "hi @Foo_Bar and @baz")
        end
      end

      context "too many users" do
        should "not allow mentioning more than 10 users" do
          comment = build(:comment, post: @post, body: 11.times.map { |i| "@user_#{i}" }.join(" "))

          assert_equal(false, comment.save)
          assert_equal(["Comment can't mention more than 10 users"], comment.errors.full_messages)
        end

        should "allow mentioning up to 10 users" do
          comment = build(:comment, post: @post, body: 10.times.map { |i| "@user_#{i}" }.join(" "))

          assert_equal(true, comment.save)
        end

        should "allow editing old comments with more than 10 mentions if the edit doesn't add mentions" do
          comment = create(:comment, post: @post)
          comment.update_columns(body: 11.times.map { |i| "@user_#{i}" }.join(" ")) # rubocop:disable Rails/SkipsModelValidations

          assert_equal(true, as(comment.creator) { comment.update(body: "#{comment.body} typo fixed", updater: comment.creator) })
          assert_equal(false, as(comment.creator) { comment.update(body: "#{comment.body} @user_11", updater: comment.creator) })
          assert_equal(["Comment can't mention more than 10 users"], comment.errors.full_messages)

          comment.reload
          assert_equal(false, as(comment.creator) { comment.update(body: comment.body.sub("@user_0", "@user_11"), updater: comment.creator) })
          assert_equal(["Comment can't mention more than 10 users"], comment.errors.full_messages)
        end
      end

      context "when the user's mention limit is exhausted" do
        setup do
          Danbooru.config.stubs(:rate_limits_enabled?).returns(true)
          @user = create(:user)
          @user2 = create(:user)
          RateLimit.create!(action: "mentions", key: @user.cache_key, points: 0, limited: false)
        end

        should "not allow mentioning new users" do
          comment = as(@user) { build(:comment, creator: @user, post: @post, body: "hi @#{@user2.name}") }

          assert_no_difference("Dmail.count") do
            assert_equal(false, as(@user) { comment.save })
          end

          assert_equal(["You've mentioned too many users recently. Wait a while and try again"], comment.errors.full_messages)
        end

        should "allow comments without new mentions" do
          comment = as(@user) { create(:comment, creator: @user, post: @post, body: "hi @#{@user2.name}", skip_mention_notifications: true) }

          assert_equal(true, as(@user) { create(:comment, creator: @user, post: @post, body: "hello").persisted? })
          assert_equal(true, as(@user) { comment.update(body: "hi again @#{@user2.name}") })
        end

        should "allow mentioning nonexistent users" do
          assert_equal(true, as(@user) { create(:comment, creator: @user, post: @post, body: "hi @nonexistent_user").persisted? })
        end
      end

      context "when the user's mention limit is not exhausted" do
        setup do
          Danbooru.config.stubs(:rate_limits_enabled?).returns(true)
          @user = create(:user)
          @user2 = create(:user)
        end

        should "charge one point per newly mentioned user" do
          comment = as(@user) { create(:comment, creator: @user, post: @post, body: "hi @#{@user2.name}") }
          as(@user) { comment.update!(body: "hi") }
          as(@user) { comment.update!(body: "hi @#{@user2.name}") }

          assert_equal(2, @user2.dmails.count)
          assert_in_delta(Mentionable::MENTION_BURST - 2, RateLimit.find_by!(action: "mentions", key: @user.cache_key).points, 0.1)
        end
      end

      context "edited by another user" do
        setup do
          @user = create(:user)
          @user2 = create(:user)
          @mod = create(:moderator_user)
          @comment = as(@user) { create(:comment, creator: @user, post: @post, body: "hi @#{@user2.name}") }
        end

        should "not allow adding new mentions" do
          @user3 = create(:user)

          assert_no_difference("Dmail.count") do
            assert_equal(false, as(@mod) { @comment.update(updater: @mod, body: "hi @#{@user2.name} @#{@user3.name}") })
          end

          assert_equal(["You can't mention users in someone else's message"], @comment.errors.full_messages)
        end

        should "allow edits that don't add new mentions" do
          assert_equal(true, as(@mod) { @comment.update(updater: @mod, body: "hello @#{@user2.name} @nonexistent_user") })
        end
      end

      should "not dmail users who can't see the post" do
        post = create(:post, is_banned: true)
        member = create(:user)
        approver = create(:approver)

        assert_no_difference("member.dmails.count") do
          assert_difference("approver.dmails.count", 1) do
            create(:comment, post: post, body: "hi @#{member.name} @#{approver.name}")
          end
        end
      end

      should "dmail members mentioned on gold-only posts" do
        post = create(:post)
        member = create(:member_user)
        Post.any_instance.stubs(:levelblocked?).returns(true)

        assert_difference("member.dmails.count", 1) do
          create(:comment, post: post, body: "hi @#{member.name}")
        end
      end

      should "not dmail the author when they mention themselves" do
        user = create(:user)

        assert_no_difference("Dmail.count") do
          create(:comment, creator: user, post: @post, body: "hi from @#{user.name}")
        end
      end
    end

    context "created by an unlimited user" do
      context "that is then deleted" do
        setup do
          @post = create(:post)
          @comment = create(:comment, post_id: @post.id)
          @comment.update(is_deleted: true)
          @post.reload
        end

        should "clear the post's last comment times" do
          assert_nil(@post.last_commented_at)
          assert_nil(@post.last_comment_bumped_at)
        end
      end

      should "not validate if the post does not exist" do
        comment = build(:comment, post_id: -1)

        assert_not(comment.valid?)
        assert_equal(["must exist"], comment.errors[:post])
      end

      should "not bump the parent post" do
        post = create(:post)
        create(:comment, do_not_bump_post: true, post: post)
        assert_nil(post.reload.last_comment_bumped_at)

        create(:comment, post: post)
        assert_not_nil(post.reload.last_comment_bumped_at)
      end

      should "not bump the post after exceeding the threshold" do
        Danbooru.config.stubs(:comment_threshold).returns(1)
        p = create(:post)
        c1 = create(:comment, post: p)
        travel(2.seconds) do
          create(:comment, post: p)
        end
        p.reload
        assert_equal(c1.created_at.to_s, p.last_comment_bumped_at.to_s)
      end

      should "always record the last_commented_at properly" do
        post = create(:post)
        Danbooru.config.stubs(:comment_threshold).returns(1)

        c1 = create(:comment, do_not_bump_post: true, post: post)
        post.reload
        assert_equal(c1.created_at.to_s, post.last_commented_at.to_s)

        travel(2.seconds) do
          c2 = create(:comment, post: post)
          post.reload
          assert_equal(c2.created_at.to_s, post.last_commented_at.to_s)
        end
      end

      should "go back to the previous comments' times when the last comment is deleted" do
        post = create(:post)
        c1 = travel_to(3.hours.ago) { create(:comment, post: post) }
        c2 = travel_to(2.hours.ago) { create(:comment, post: post, do_not_bump_post: true) }
        c3 = travel_to(1.hour.ago) { create(:comment, post: post) }

        c3.update!(is_deleted: true)
        assert_equal(c2.created_at.to_s, post.reload.last_commented_at.to_s)
        assert_equal(c1.created_at.to_s, post.last_comment_bumped_at.to_s)
      end

      should_when_fixed "clear the post's last comment times when all comments are deleted, oldest first (#7208)" do
        post = create(:post)
        c1 = travel_to(2.hours.ago) { create(:comment, post: post) }
        c2 = travel_to(1.hour.ago) { create(:comment, post: post) }

        c1.update!(is_deleted: true)
        c2.update!(is_deleted: true)
        assert_nil(post.reload.last_commented_at)
        assert_nil(post.last_comment_bumped_at)
      end

      should "be searchable" do
        c1 = create(:comment, body: "aaa bbb ccc")
        c2 = create(:comment, body: "aaa ddd")
        c3 = create(:comment, body: "eee")

        assert_search_equals([c2, c1], body_matches: "aaa")
      end

      should "not sort deleted comments by score for users who can't see their score" do
        c1 = create(:comment, score: 1)
        c2 = create(:comment, score: 5, is_deleted: true)

        assert_equal([c1], Comment.search({ order: "score" }, create(:user)).to_a)
        assert_equal([c2, c1], Comment.search({ order: "score" }, create(:moderator_user)).to_a)
        assert_equal([c1, c2], Comment.search({ order: "score_asc" }, create(:moderator_user)).to_a)
      end

      should "be searchable by words that are stopwords" do
        c1 = create(:comment, body: "I don't know")
        c2 = create(:comment, body: "eee")

        assert_search_equals([c1], body_matches: "don't")
      end

      should "default to id_desc order when searched with no options specified" do
        comms = create_list(:comment, 3)

        assert_search_equals([comms[2], comms[1], comms[0]])
      end

      context "that is edited by a moderator" do
        should "create a mod action" do
          @mod = create(:moderator_user)
          @comment = create(:comment)
          @comment.update(body: "nope", updater: @mod)

          assert_equal(1, ModAction.count)
          assert_equal("comment_update", ModAction.last.category)
          assert_equal(@comment, ModAction.last.subject)
          assert_equal(@mod, ModAction.last.creator)
        end
      end

      context "that is quoted" do
        should "strip [quote] tags correctly" do
          comment = create(:comment, body: <<~EOS)
            paragraph one

            [quote]
            somebody said:

            blah blah blah
            [/QUOTE]

            paragraph two
          EOS

          assert_equal(<<~EOS, comment.quoted_response)
            [quote]
            #{comment.creator.name} said in comment ##{comment.id}:

            paragraph one

            paragraph two
            [/quote]

          EOS
        end
      end
    end

    context "during validation" do
      subject { build(:comment) }

      should_not allow_value("").for(:body)
      should validate_length_of(:body).is_at_most(15_000)
      should_not allow_value((["!post #1"] * 10).join("\n")).for(:body)
      should allow_value("a\n" * 1000).for(:body)
      should_not allow_value("[expand]#{"a\n" * 1000}[/expand]").for(:body)

      should_not allow_values(nil, "no").for(:is_deleted).with_message("must be true or false")
      should_not allow_values(nil, "no").for(:is_sticky).with_message("must be true or false")
      should_not allow_values(nil, "no").for(:do_not_bump_post).with_message("must be true or false")

      should "not allow more than #{DText::MAX_TAG_REQUEST_EMBEDS} tag request embeds" do
        valid_body = "[bur:1]\n[ta:2]\n[ti:3]"
        assert_equal(true, build(:comment, body: valid_body).valid?)

        invalid_comment = build(:comment, body: "#{valid_body}\n[bur:4]").tap(&:validate)
        assert_includes(invalid_comment.errors[:body], "can't include more than #{DText::MAX_TAG_REQUEST_EMBEDS} [bur], [ta], or [ti] embeds")
      end

      should "allow deleting old comments that are over the embed and line limits" do
        comment = create(:comment)
        comment.update_columns(body: "!post #1\n!post #2\n#{"a\n" * 1001}")
        comment.reload

        assert_equal(true, comment.update(is_deleted: true, updater: create(:moderator_user)))
      end

      should "not allow comments with more than 1000 lines" do
        comment = build(:comment, body: "a\n" * 1001).tap(&:validate)

        assert_includes(comment.errors[:body], "can't be more than 1000 lines long")
      end

      should "not apply the line limits to the system user" do
        comment = create(:comment, creator: User.system, body: "a\n" * 1001)
        assert_equal(true, comment.persisted?)

        other_comment = create(:comment, body: "abc")
        assert_equal(true, other_comment.update(body: "a\n" * 1001, updater: User.system))
      end

      should "apply the line limits to other users editing a comment created by the system user" do
        comment = create(:comment, creator: User.system, body: "abc")
        comment.update(body: "a\n" * 1001, updater: create(:moderator_user))

        assert_includes(comment.errors[:body], "can't be more than 1000 lines long")
      end

      should "not allow more than #{Comment::MAX_LINKS} links" do
        valid_body = (1..Comment::MAX_LINKS).map { |i| "[[tag_#{i}]]" }.join(" ")
        assert_equal(true, build(:comment, body: valid_body).valid?)

        invalid_comment = build(:comment, body: "#{valid_body} topic #1").tap(&:validate)
        assert_includes(invalid_comment.errors[:body], "can't include more than #{Comment::MAX_LINKS} links")
      end

      should "not allow links longer than 2048 bytes" do
        comment = build(:comment, body: "https://www.example.com/#{"a" * 3000}").tap(&:validate)
        assert_equal(["can't include links longer than 2048 bytes"], comment.errors[:body])
      end

      should "not check the number of links when the body is too long" do
        comment = build(:comment, body: (1..6_000).map { |i| "[[tag_#{i}]]" }.join(" ")).tap(&:validate)
        assert_equal(["is too long (maximum is 15000 characters)"], comment.errors[:body])
      end

      should "not allow more than one image" do
        assert_equal(true, build(:comment, body: "!post #1").valid?)

        comment = build(:comment, body: "!post #1\n!asset #2").tap(&:validate)
        assert_equal(["can't include more than 1 image"], comment.errors[:body])
      end

      should "not allow more than 5 stickers" do
        assert_equal(true, build(:comment, body: ":smile:\n\n" * 5).valid?)

        comment = build(:comment, body: ":smile:\n\n" * 6).tap(&:validate)
        assert_equal(["can't include more than 5 stickers"], comment.errors[:body])
      end

      should "not allow NSFW media embeds" do
        post = create(:post, rating: "e")
        comment = build(:comment, post: build(:post, rating: "g"), body: "!post ##{post.id}").tap(&:validate)

        assert_includes(comment.errors[:body], "can't include a explicit image on a general post")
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
