require "test_helper"

class ForumPostTest < ActiveSupport::TestCase
  context "A forum post" do
    setup do
      @user = create(:user)
      @topic = create(:forum_topic)
    end

    context "that mentions a user" do
      context "in a quote block" do
        setup do
          @user2 = create(:user)
        end

        should "not create a dmail" do
          assert_difference("Dmail.count", 0) do
            create(:forum_post, topic_id: @topic.id, body: "[quote]@#{@user2.name}[/quote]")
          end

          assert_difference("Dmail.count", 0) do
            create(:forum_post, topic_id: @topic.id, body: "[quote]@#{@user2.name}[/quote] blah [quote]@#{@user2.name}[/quote]")
          end

          assert_difference("Dmail.count", 0) do
            create(:forum_post, topic_id: @topic.id, body: "[quote][quote]@#{@user2.name}[/quote][/quote]")
          end

          assert_difference("Dmail.count", 1) do
            create(:forum_post, topic_id: @topic.id, body: "[quote]@#{@user2.name}[/quote] @#{@user2.name}")
          end
        end
      end

      context "outside a quote block" do
        setup do
          @user2 = create(:user)
          @post = build(:forum_post, creator: @user, topic: @topic, body: <<~EOF)
            [quote]
              someone said:
              hello!
            [/quote]

            Hey @#{@user2.name} check this out!
          EOF
        end

        should "create a dmail and strip quote blocks" do
          assert_difference("Dmail.count", 1) do
            @post.save
          end

          dmail = Dmail.last
          assert_equal(<<~EOS.strip, dmail.body)
            @#{@user.name} mentioned you in forum ##{@post.id} ("#{@topic.title}":[/forum_topics/#{@topic.id}?page=1]). This is an excerpt from the message:

            [quote]
            Hey @#{@user2.name} check this out!
            [/quote]
          EOS
        end
      end

      context "with a long message" do
        setup do
          @user2 = create(:user)
          @post = build(:forum_post, creator: @user, topic: @topic, body: ("hello this is a long message\n\n" * 10) + "Hey @#{@user2.name} check this out!" + ("\n\nhello this is a long message" * 10))
        end

        should "split paragraphs and only send an excerpt" do
          assert_difference("Dmail.count", 1) do
            @post.save
          end

          dmail = Dmail.last
          assert_equal(<<~EOS.strip, dmail.body)
            @#{@user.name} mentioned you in forum ##{@post.id} ("#{@topic.title}":[/forum_topics/#{@topic.id}?page=1]). This is an excerpt from the message:

            [quote]
            [...]
            hello this is a long message

            Hey @#{@user2.name} check this out!

            hello this is a long message
            [...]
            [/quote]
          EOS
        end
      end

      should "truncate the dmail title if the topic title is too long" do
        user2 = create(:user)
        topic = create(:forum_topic, title: "a" * 200)

        assert_difference("user2.dmails.count", 1) do
          as(@user) { create(:forum_post, creator: @user, topic: topic, body: "hi @#{user2.name}") }
        end

        assert_equal(200, user2.dmails.last.title.length)
        assert(user2.dmails.last.title.start_with?("#{@user.name} mentioned you in topic ##{topic.id} (aaa"))
      end

      should "leave out the excerpt if it is too long" do
        user2 = create(:user)
        post = as(@user) { create(:forum_post, creator: @user, topic: @topic, body: "#{"a" * 60_000} @#{user2.name}") }

        assert_equal(<<~EOS.strip, user2.dmails.last.body)
          @#{@user.name} mentioned you in forum ##{post.id} ("#{@topic.title}":[/forum_topics/#{@topic.id}?page=1]).
        EOS
      end

      should "not send a mention to yourself" do
        assert_no_difference("Dmail.count") do
          as(@user) { create(:forum_post, creator: @user, body: "hi from @#{@user.name}") }
        end
      end

      should "not fail when mentioning a nonexistent user" do
        assert_no_difference("Dmail.count") do
          as(@user) { create(:forum_post, creator: @user, body: "hi from @nonamethanks") }
        end
      end

      should "not dmail users who can't see the topic" do
        topic = create(:mod_up_forum_topic)
        member = create(:user)
        mod = create(:moderator_user)

        assert_no_difference("member.dmails.count") do
          assert_difference("mod.dmails.count", 1) do
            create(:forum_post, topic: topic, body: "hi @#{member.name} @#{mod.name}")
          end
        end
      end

      should "not apply the mention limits to posts made by DanbooruBot" do
        Danbooru.config.stubs(:rate_limits_enabled?).returns(true)
        RateLimit.create!(action: "mentions", key: User.system.cache_key, points: 0, limited: false)
        users = create_list(:user, 2)
        body = [*users.map { |user| "@#{user.name}" }, *11.times.map { |i| "@user_#{i}" }].join(" ")

        post = as(@user) { create(:forum_post, creator: User.system, topic: @topic, body: body) }

        assert_equal(true, post.persisted?)
        assert_equal(1, users.first.dmails.count)
      end

      should "allow mentioning up to 10 users" do
        body = 10.times.map { |i| "@user_#{i}" }.join(" ")
        post = build(:forum_post, creator: @user, topic: @topic, body: body)

        assert_equal(true, post.valid?)
      end

      should "not allow mentioning more than 10 users" do
        body = 11.times.map { |i| "@user_#{i}" }.join(" ")
        post = build(:forum_post, creator: @user, topic: @topic, body: body)

        assert_equal(false, post.save)
        assert_equal(["Post can't mention more than 10 users"], post.errors.full_messages)
      end

      should "not count repeated mentions or mentions in quotes towards the limit" do
        body = ("@foo " * 20) + "[quote]#{11.times.map { |i| "@user_#{i}" }.join(" ")}[/quote]"
        post = build(:forum_post, creator: @user, topic: @topic, body: body)

        assert_equal(true, post.valid?)
      end

      should "not allow editing a post to mention more than 10 users" do
        post = create(:forum_post, creator: @user, topic: @topic, body: "hello")
        post.update(body: 11.times.map { |i| "@user_#{i}" }.join(" "))

        assert_equal(["Post can't mention more than 10 users"], post.errors.full_messages)
      end
    end

    context "that belongs to a topic with several pages of posts" do
      setup do
        Danbooru.config.stubs(:posts_per_page).returns(3)
        @posts = []
        9.times do
          @posts << create(:forum_post, topic_id: @topic.id, body: rand(100_000))
        end
        travel(2.seconds) do
          @posts << create(:forum_post, topic_id: @topic.id, body: rand(100_000))
        end
      end

      context "that is deleted" do
        should "update the topic's updated_at timestamp" do
          @mod = create(:moderator_user)

          assert_equal(@posts[-1].updated_at.to_i, @topic.reload.updated_at.to_i)
          @posts[-1].delete!(@mod)

          assert_equal(@posts[-2].updated_at.to_i, @topic.reload.updated_at.to_i)
        end
      end

      should "know which page it's on" do
        assert_equal(2, @posts[3].forum_topic_page)
        assert_equal(2, @posts[4].forum_topic_page)
        assert_equal(2, @posts[5].forum_topic_page)
        assert_equal(3, @posts[6].forum_topic_page)
      end

      should "update the topic's updated_at when deleted" do
        @posts.last.destroy
        @topic.reload
        assert_equal(@posts[8].updated_at.to_s, @topic.updated_at.to_s)
      end
    end

    should "update the topic when created" do
      @original_topic_updated_at = @topic.updated_at
      travel(1.second) do
        create(:forum_post, topic_id: @topic.id)
      end

      assert_not_equal(@original_topic_updated_at.to_s, @topic.reload.updated_at.to_s)
    end

    should "update the topic's response count when created and destroyed" do
      post = create(:forum_post, topic: @topic)
      assert_equal(1, @topic.reload.response_count)

      post.reload.destroy!
      assert_equal(0, @topic.reload.response_count)
    end

    should "count both replies when they're made from old copies of the topic" do
      first_copy = ForumTopic.find(@topic.id)
      second_copy = ForumTopic.find(@topic.id)

      assert_difference("@topic.reload.response_count", 2) do
        create(:forum_post, topic: first_copy)
        create(:forum_post, topic: second_copy)
      end
    end

    should "not be undeletable while its topic is deleted" do
      post = create(:forum_post, topic: @topic, is_deleted: true)
      @topic.update!(is_deleted: true, updater: create(:moderator_user))
      moderator = create(:moderator_user)
      as(moderator) { post.reload.undelete!(moderator) }

      assert_equal(["Can't undelete post without undeleting the topic first"], post.errors.full_messages)
      assert_equal(true, post.reload.is_deleted?)
    end

    should "update the topic when updated only for the original post" do
      posts = []
      3.times do
        posts << create(:forum_post, topic_id: @topic.id, body: rand(100_000))
      end

      # updating the original post
      travel(1.second) do
        posts.first.update(body: "xxx")
      end
      @topic.reload
      assert_equal(posts.first.updated_at.to_s, @topic.updated_at.to_s)

      # updating a non-original post
      travel(2.seconds) do
        posts.last.update(body: "xxx")
      end
      assert_equal(posts.first.updated_at.to_s, @topic.updated_at.to_s)
    end

    should "be searchable by body content" do
      post = create(:forum_post, topic: @topic, body: "xxx")

      assert_search_equals(post, body_matches: "xxx")
      assert_search_equals([], body_matches: "aaa")
    end

    should "initialize its updater" do
      post = create(:forum_post, topic: @topic, creator: @user)
      assert_equal(@user, post.updater)
    end

    context "updated by a second user" do
      should "record its updater" do
        @post = create(:forum_post)
        @second_user = create(:user)

        @post.update(body: "abc", updater: @second_user)
        assert_equal(@second_user, @post.updater)
      end
    end

    context "during validation" do
      subject { build(:forum_post) }

      should_not allow_value("").for(:body)
      should_not allow_value(" ").for(:body)
      should_not allow_value("\u200B").for(:body)
      should validate_length_of(:body).is_at_most(200_000)
      should_not allow_value((["!post #1"] * 10).join("\n")).for(:body)
      should_not allow_value("a\r\n\r\n" * 1001).for(:body)
      should allow_value("a\r\n\r\n" * 1000).for(:body)
      should_not allow_value("[expand][code]#{"a\n" * 1000}[/code][/expand]").for(:body)

      should "not allow removing the BUR from a BUR's forum post" do
        bur = create(:bulk_update_request)
        forum_post = bur.forum_post

        forum_post.body = "no bur here"
        assert_equal(false, forum_post.valid?)
        assert_includes(forum_post.errors[:body], "must contain [bur:#{bur.id}]")

        forum_post.body = "[code][bur:#{bur.id}][/code]"
        assert_equal(false, forum_post.valid?)

        forum_post.body = "[bur:#{bur.id}]\n\nnew reason"
        assert_equal(true, forum_post.valid?)
      end

      should "allow editing a BUR's forum post when the BUR's ID has leading zeros" do
        bur = create(:bulk_update_request)
        bur.forum_post.body = "[bur:0#{bur.id}]\n\nnew reason"

        assert_equal([bur.id], bur.forum_post.dtext_body.embedded_bur_ids)
        assert_equal(true, bur.forum_post.valid?)
      end

      should "allow editing an old BUR forum post that doesn't contain the BUR" do
        bur = create(:bulk_update_request)
        forum_post = bur.forum_post
        forum_post.update_columns(body: "old bulk update request")

        forum_post.body = "edited bulk update request"
        assert_equal(true, forum_post.valid?)
      end

      should "check for the BUR even if the post had many other BUR embeds before its own" do
        bur = create(:bulk_update_request)
        forum_post = bur.forum_post
        many_burs = (1..25).map { |n| "[bur:#{n + bur.id}]" }.join("\n")
        forum_post.update_columns(body: "#{many_burs}\n[bur:#{bur.id}]")

        forum_post.body = "no bur here"
        assert_equal(false, forum_post.valid?)
        assert_includes(forum_post.errors[:body], "must contain [bur:#{bur.id}]")

        forum_post.body = "[bur:#{bur.id}]\n\ncleaned up"
        assert_equal(true, forum_post.valid?)
      end

      should "not allow more than #{DText::MAX_TAG_REQUEST_EMBEDS} tag request embeds" do
        valid_body = "[bur:1]\n[ta:2]\n[ti:3]"
        assert_equal(true, build(:forum_post, body: valid_body).valid?)

        invalid_post = build(:forum_post, body: "#{valid_body}\n[bur:4]").tap(&:validate)
        assert_includes(invalid_post.errors[:body], "can't include more than #{DText::MAX_TAG_REQUEST_EMBEDS} [bur], [ta], or [ti] embeds")
      end

      should "not allow posts with more than 1000 lines" do
        forum_post = build(:forum_post, body: "a\n" * 1001).tap(&:validate)

        assert_includes(forum_post.errors[:body], "can't be more than 1000 lines long")
      end

      should "not apply the line limits to the system user" do
        forum_post = create(:forum_post, creator: User.system, body: "a\n" * 1001)
        assert_equal(true, forum_post.persisted?)

        other_post = create(:forum_post, body: "abc")
        assert_equal(true, other_post.update(body: "a\n" * 1001, updater: User.system))
      end

      should "not apply the link limits to the system user" do
        forum_post = create(:forum_post, creator: User.system, body: (1..(ForumPost::MAX_FORUM_LINKS + 1)).map { "forum ##{it}" }.join("\n"))
        assert_equal(true, forum_post.persisted?)
      end

      should "apply the line limits to other users editing a post created by the system user" do
        forum_post = create(:forum_post, creator: User.system, body: "abc")
        forum_post.update(body: "a\n" * 1001, updater: create(:moderator_user))

        assert_includes(forum_post.errors[:body], "can't be more than 1000 lines long")
      end

      should "not allow more than #{ForumPost::MAX_LINKS} links" do
        valid_body = (1..ForumPost::MAX_LINKS).map { |i| "[[tag_#{i}]]" }.join(" ")
        assert_equal(true, build(:forum_post, body: valid_body).valid?)

        invalid_post = build(:forum_post, body: "#{valid_body} topic #1").tap(&:validate)
        assert_includes(invalid_post.errors[:body], "can't include more than #{ForumPost::MAX_LINKS} links")
      end

      should "not allow links longer than 2048 bytes" do
        forum_post = build(:forum_post, body: "https://www.example.com/#{"a" * 3000}").tap(&:validate)
        assert_equal(["can't include links longer than 2048 bytes"], forum_post.errors[:body])
      end

      should "only allow editing posts that already have more than #{ForumPost::MAX_LINKS} links if no links are added" do
        links = (0..ForumPost::MAX_LINKS).map { |i| "[[tag_#{i}]]" }.join(" ")
        forum_post = create(:forum_post, body: "hello")
        forum_post.update_columns(body: links) # rubocop:disable Rails/SkipsModelValidations
        forum_post.reload

        assert_equal(true, forum_post.update(body: "#{links} abc"))
        assert_equal(false, forum_post.update(body: "#{links} [[abc]]"))
        assert_equal(["can't include more than #{ForumPost::MAX_LINKS} links"], forum_post.errors[:body])
      end

      should "not check the number of links when the body is too long" do
        body = (0..ForumPost::MAX_LINKS).map { |i| "[[tag_#{i}]]" }.join(" ") + ("a" * ForumPost::MAX_BODY_LENGTH)
        forum_post = build(:forum_post, body: body).tap(&:validate)
        assert_equal(["is too long (maximum is 200000 characters)"], forum_post.errors[:body])
      end

      should "not allow more than #{ForumPost::MAX_FORUM_LINKS} forum post and topic links" do
        valid_body = (1..ForumPost::MAX_FORUM_LINKS).map { |i| "forum ##{i}" }.join(" ")
        assert_equal(true, build(:forum_post, body: valid_body).valid?)

        invalid_post = build(:forum_post, body: "#{valid_body} topic #1").tap(&:validate)
        assert_includes(invalid_post.errors[:body], "can't include more than #{ForumPost::MAX_FORUM_LINKS} links to forum posts or topics")
      end

      context "for an existing post with more than #{ForumPost::MAX_FORUM_LINKS} forum links" do
        setup do
          @forum_links = (1..(ForumPost::MAX_FORUM_LINKS + 5)).map { |i| "forum ##{i}" }
          @forum_post = create(:forum_post, body: "hello")
          @forum_post.update_columns(body: @forum_links.join(" "))
          @forum_post.reload
        end

        should "allow edits that don't change the forum links" do
          assert_equal(true, @forum_post.update(body: "#{@forum_links.join(" ")} edited"))
        end

        should "allow edits that remove forum links" do
          assert_equal(true, @forum_post.update(body: @forum_links.drop(1).join(" ")))
        end

        should "not allow edits that add new forum links" do
          assert_equal(false, @forum_post.update(body: "#{@forum_links.join(" ")} topic #1"))
          assert_includes(@forum_post.errors[:body], "can't include more than #{ForumPost::MAX_FORUM_LINKS} links to forum posts or topics")
        end
      end

      should "not count wiki links toward the forum link limit" do
        forum_links = (1..ForumPost::MAX_FORUM_LINKS).map { |i| "forum ##{i}" }.join(" ")
        assert_equal(true, build(:forum_post, body: "#{forum_links} [[touhou]] [[kantai_collection]]").valid?)
      end

      should "not allow more than 5 images" do
        assert_equal(true, build(:forum_post, body: "!post #1\n!post #2\n!post #3\n!asset #4\n!asset #5").valid?)

        forum_post = build(:forum_post, body: "!post #1\n!post #2\n!post #3\n!asset #4\n!asset #5\n!asset #6").tap(&:validate)
        assert_equal(["can't include more than 5 images"], forum_post.errors[:body])
      end

      should "not allow more than 5 stickers" do
        assert_equal(true, build(:forum_post, body: ":smile:\n\n" * 5).valid?)

        forum_post = build(:forum_post, body: ":smile:\n\n" * 6).tap(&:validate)
        assert_equal(["can't include more than 5 stickers"], forum_post.errors[:body])
      end

      should "not allow more than 100 emoji" do
        assert_equal(true, build(:forum_post, body: "hi #{":smile: " * 100}").valid?)

        forum_post = build(:forum_post, body: "hi #{":smile: " * 101}").tap(&:validate)
        assert_equal(["can't include more than 100 emojis"], forum_post.errors[:body])
      end

      should "not allow videos larger than 1 MB" do
        small_video = create(:post, rating: "g", file_ext: "mp4", file_size: 1.megabyte)
        large_video = create(:post, rating: "g", file_ext: "mp4", file_size: 1.megabyte + 1)
        large_image = create(:post, rating: "g", file_ext: "jpg", file_size: 10.megabytes)

        assert_equal(true, build(:forum_post, body: "!post ##{small_video.id}").valid?)
        assert_equal(true, build(:forum_post, body: "!post ##{large_image.id}").valid?)

        forum_post = build(:forum_post, body: "!post ##{large_video.id}").tap(&:validate)
        assert_equal(["can't include videos larger than 1 MB"], forum_post.errors[:body])
      end

      should "not allow media assets that are videos larger than 1 MB" do
        small_video = create(:media_asset, file_ext: "mp4", file_size: 1.megabyte)
        large_video = create(:media_asset, file_ext: "mp4", file_size: 1.megabyte + 1)

        assert_equal(true, build(:forum_post, body: "!asset ##{small_video.id}").valid?)

        forum_post = build(:forum_post, body: "!asset ##{large_video.id}").tap(&:validate)
        assert_equal(["can't include videos larger than 1 MB"], forum_post.errors[:body])
      end

      should "not allow NSFW media embeds" do
        post = create(:post, rating: "e")
        forum_post = build(:forum_post, body: "!post ##{post.id}").tap(&:validate)

        assert_includes(forum_post.errors[:body], "can't include NSFW images")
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

    context "#send_discord_notification" do
      should "send notifications for both the original post and replies in normal topics" do
        op = create(:forum_post, topic: @topic)
        reply = create(:forum_post, topic: @topic)

        DiscordWebhookService.any_instance.expects(:post_message).with(op).once
        DiscordWebhookService.any_instance.expects(:post_message).with(reply).once

        op.send_discord_notification
        reply.send_discord_notification
      end

      should "send notifications only for moderator posts in a Contests topic" do
        mod = create(:moderator_user)
        contest_topic = create(:forum_topic, category: "Contests", creator: mod)
        mod_op = create(:forum_post, topic: contest_topic, creator: mod)
        user_reply = create(:forum_post, topic: contest_topic, creator: @user)
        mod_reply = create(:forum_post, topic: contest_topic, creator: mod)

        DiscordWebhookService.any_instance.expects(:post_message).with(mod_op).once
        DiscordWebhookService.any_instance.expects(:post_message).with(user_reply).never
        DiscordWebhookService.any_instance.expects(:post_message).with(mod_reply).once

        mod_op.send_discord_notification
        user_reply.send_discord_notification
        mod_reply.send_discord_notification
      end

      should "not send a notification for a private Contests topic" do
        mod = create(:moderator_user)
        contest_topic = create(:forum_topic, category: "Contests", min_level: User::Levels::MODERATOR, creator: mod)
        op = create(:forum_post, topic: contest_topic, creator: mod)

        DiscordWebhookService.any_instance.expects(:post_message).never

        op.send_discord_notification
      end
    end

    context "with forum post links" do
      should "create, update, and remove forum_post_link dtext_links" do
        target1 = create(:forum_post, topic: @topic)
        target2 = create(:forum_post, topic: @topic)
        post = create(:forum_post, topic: @topic, body: "See forum ##{target1.id}")

        assert_equal([target1.id.to_s], post.dtext_links.forum_post_link.pluck(:link_target))

        post.update!(body: "See forum ##{target2.id}")
        assert_equal([target2.id.to_s], post.dtext_links.forum_post_link.pluck(:link_target))

        post.update!(body: "No links")
        assert_equal([], post.dtext_links.forum_post_link.pluck(:link_target))
      end

      should "find the forum posts linking to a forum post or forum topic" do
        target = create(:forum_post)
        reply1 = create(:forum_post, topic: target.topic, body: "forum ##{target.id} and https://danbooru.donmai.us/forum_posts/#{target.id}")
        reply2 = create(:forum_post, body: "forum ##{target.id}")
        topic_reply = create(:forum_post, body: "topic ##{target.topic_id} forum ##{target.id + 1000}")
        create(:wiki_page, body: "forum ##{target.id} topic ##{target.topic_id}")

        assert_equal(true, target.is_original_post?)
        assert_equal([topic_reply.id, reply2.id, reply1.id], ForumPost.linked_to_forum_post(target).order(id: :desc).pluck(:id))
        assert_equal([], ForumPost.linked_to_forum_post(reply1).pluck(:id))
      end

      should "list every post linking to a forum post or forum topic, including deleted posts" do
        target = create(:forum_post, topic: @topic)
        reply1 = create(:forum_post, topic: @topic, body: "forum ##{target.id} and https://danbooru.donmai.us/forum_posts/#{target.id}")
        reply2 = create(:forum_post, body: "forum ##{target.id}", is_deleted: true)
        topic_reply = create(:forum_post, body: "topic ##{@topic.id} forum ##{target.id + 1000}")
        create(:wiki_page, body: "forum ##{target.id} topic ##{@topic.id}")

        assert_equal([reply1.id, reply2.id].sort, target.linking_forum_posts.pluck(:id).sort)
        assert_equal([topic_reply.id], @topic.linking_forum_posts.pluck(:id))
      end

      should "return at most `limit` replies to each post, newest first, with the total number of replies" do
        target1 = create(:forum_post, topic: @topic)
        target2 = create(:forum_post, topic: @topic)
        replies1 = create_list(:forum_post, 3, body: "forum ##{target1.id}")
        reply2 = create(:forum_post, body: "forum ##{target2.id} forum ##{target1.id}")

        replies = ForumPost.replies_for([target1, target2], User.anonymous, limit: 2, forum_topic: @topic)

        assert_equal([reply2.id, replies1.last.id], replies[target1.id].map(&:id))
        assert_equal([4, 4], replies[target1.id].map(&:total_replies))
        assert_equal([reply2.id], replies[target2.id].map(&:id))
        assert_equal([1], replies[target2.id].map(&:total_replies))
      end

      should "store every forum post link" do
        post = create(:forum_post, topic: @topic, body: (1..ForumPost::MAX_FORUM_LINKS).map { |i| "forum ##{i}" }.join(" "))

        assert_equal((1..ForumPost::MAX_FORUM_LINKS).map(&:to_s).sort, post.dtext_links.forum_post_link.pluck(:link_target).sort)
      end

      should "create, update, and remove forum_topic_link dtext_links" do
        other_topic = create(:forum_topic)
        post = create(:forum_post, topic: @topic, body: "See topic ##{@topic.id}")

        assert_equal([@topic.id.to_s], post.dtext_links.forum_topic_link.pluck(:link_target))

        post.update!(body: "See topic ##{other_topic.id}")
        assert_equal([other_topic.id.to_s], post.dtext_links.forum_topic_link.pluck(:link_target))

        post.update!(body: "No links")
        assert_equal([], post.dtext_links.forum_topic_link.pluck(:link_target))
      end
    end
  end
end
