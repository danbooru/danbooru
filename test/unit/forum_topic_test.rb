require "test_helper"

class ForumTopicTest < ActiveSupport::TestCase
  context "A forum topic" do
    setup do
      freeze_time
      @user = create(:user)
      @topic = create(:forum_topic, title: "xxx", creator: @user)
    end

    should "be in the General category by default" do
      assert_equal("General", ForumTopic.new.category)
    end

    context "preloading the original post" do
      should "only load the first post of each topic" do
        topic2 = create(:forum_topic)
        op1 = create(:forum_post, topic: @topic)
        op2 = create(:forum_post, topic: topic2)
        create_list(:forum_post, 2, topic: @topic)
        create_list(:forum_post, 2, topic: topic2)

        loaded = 0
        callback = ->(*, payload) { loaded += payload[:record_count] if payload[:class_name] == "ForumPost" }
        topics = ActiveSupport::Notifications.subscribed(callback, "instantiation.active_record") do
          ForumTopic.where(id: [@topic.id, topic2.id]).order(:id).includes(:original_post).load
        end

        assert_equal([op1, op2], topics.map(&:original_post))
        assert_equal(2, loaded)
      end
    end

    context "#bulk_update_request_status" do
      setup do
        @topic.update!(category: "Tags")
      end

      should "be nil for a topic without any BURs" do
        assert_nil(@topic.bulk_update_request_status)
      end

      should "be pending if any BUR is pending" do
        create(:bulk_update_request, forum_topic: @topic, status: "approved")
        create(:bulk_update_request, forum_topic: @topic, status: "pending")

        assert_equal(:pending, @topic.reload.bulk_update_request_status)
      end

      should "be approved if every BUR is approved" do
        create(:bulk_update_request, forum_topic: @topic, status: "approved")

        assert_equal(:approved, @topic.reload.bulk_update_request_status)
      end

      should "be rejected if every BUR is rejected" do
        create(:bulk_update_request, forum_topic: @topic, status: "rejected")

        assert_equal(:rejected, @topic.reload.bulk_update_request_status)
      end

      should "be nil if some BURs are approved and others are rejected" do
        create(:bulk_update_request, forum_topic: @topic, status: "approved")
        create(:bulk_update_request, forum_topic: @topic, status: "rejected")

        assert_nil(@topic.reload.bulk_update_request_status)
      end

      should "only be approved or rejected for topics in the Tags category" do
        create(:bulk_update_request, forum_topic: @topic, status: "approved")
        @topic.update!(category: "General")

        assert_nil(@topic.reload.bulk_update_request_status)
      end
    end

    context "#mark_as_read!" do
      context "without a previous visit" do
        should "create a new visit" do
          @topic.mark_as_read!(@user)
          @user.reload
          assert_equal(@topic.updated_at.to_i, @user.last_forum_read_at.to_i)
        end
      end

      should "mark the whole forum as read when the only unread topics left are ones the user can't see" do
        create(:forum_topic, min_level: "Moderator", creator: create(:moderator_user))
        @topic.mark_as_read!(@user)

        assert_equal(Time.zone.now.to_i, @user.reload.last_forum_read_at.to_i)
      end

      context "with a previous visit" do
        setup do
          create(:forum_topic_visit, user: @user, forum_topic: @topic, last_read_at: 1.day.ago)
        end

        should "update the visit" do
          @topic.mark_as_read!(@user)
          @user.reload
          assert_equal(@topic.updated_at.to_i, @user.last_forum_read_at.to_i)
        end
      end

      context "when another request creates the visit at the same time" do
        should "update the other request's visit" do
          visit = create(:forum_topic_visit, user: @user, forum_topic: @topic, last_read_at: 1.day.ago)
          ForumTopicVisit.stubs(:find_by).returns(nil)
          ForumTopicVisit.const_get(:ActiveRecord_Relation).any_instance.stubs(:find_by).returns(nil)

          @topic.mark_as_read!(@user)

          assert_equal([visit], ForumTopicVisit.where(user: @user, forum_topic: @topic).to_a)
          assert_equal(@topic.updated_at.to_i, visit.reload.last_read_at.to_i)
        end
      end

      should "mark a topic marked as unread as read again" do
        create(:forum_topic_visit, user: @user, forum_topic: @topic, last_read_at: 1.day.ago, status: :unread)

        @topic.mark_as_read!(@user)

        assert_equal(true, as(@user) { @topic.reload.is_read? })
      end

      should "keep an ignored topic ignored" do
        visit = create(:forum_topic_visit, user: @user, forum_topic: @topic, last_read_at: 1.day.ago, status: :ignored)

        @topic.mark_as_read!(@user)

        assert_equal("ignored", visit.reload.status)
      end
    end

    context "read status" do
      setup do
        @old_topic = create(:forum_topic, updated_at: 2.days.ago)
        @user.update!(last_forum_read_at: 1.day.ago)
      end

      should "count a topic marked as unread as unread, even if the forum was read after the topic was updated" do
        create(:forum_topic_visit, user: @user, forum_topic: @old_topic, last_read_at: @old_topic.updated_at, status: :unread)

        assert_equal(false, as(@user) { @old_topic.reload.is_read? })
        assert_includes(ForumTopic.unread_by_user(@user), @old_topic)
        assert_not_includes(ForumTopic.read_by_user(@user), @old_topic)
      end

      should "count an ignored topic as read, even after it's updated" do
        create(:forum_topic_visit, user: @user, forum_topic: @topic, last_read_at: 2.days.ago, status: :ignored)

        assert_equal(true, as(@user) { @topic.reload.is_read? })
        assert_includes(ForumTopic.read_by_user(@user), @topic)
        assert_not_includes(ForumTopic.unread_by_user(@user), @topic)
      end
    end

    context "constructed with nested attributes for its original post" do
      should "create a matching forum post" do
        assert_difference(["ForumTopic.count", "ForumPost.count"], 1) do
          @topic = create(:forum_topic, creator: @user, title: "abc", original_post_attributes: { body: "abc", creator: @user })

          assert_equal(@user, @topic.creator)
          assert_equal(@user, @topic.updater)
          assert_equal(@user, @topic.original_post.creator)
          assert_equal(@user, @topic.original_post.updater)
        end
      end
    end

    should "be searchable by title" do
      assert_search_equals(@topic, title: "xxx")
      assert_search_equals([], title: "aaa")
    end

    should "be searchable by category id" do
      assert_search_equals(@topic, category_id: 0)
      assert_search_equals([], category_id: 1)
    end

    should "initialize its updater" do
      assert_equal(@user, @topic.updater)
    end

    context "with multiple posts" do
      should "delete all forum posts when the topic is deleted" do
        create_list(:forum_post, 5, topic: @topic)

        @topic.soft_delete!(updater: @user)

        assert_equal(true, @topic.forum_posts.all?(&:is_deleted?))
        assert_equal(true, @topic.forum_posts.all? { |post| post.updater == @user })
      end

      should "undelete all forum posts when the topic is undeleted" do
        create_list(:forum_post, 5, topic: @topic)

        @topic.soft_delete!(updater: @user)
        @topic.undelete!(updater: @user)

        assert_equal(true, @topic.forum_posts.none?(&:is_deleted?))
        assert_equal(true, @topic.forum_posts.all? { |post| post.updater == @user })
      end
    end

    context "during validation" do
      subject { build(:forum_topic) }

      should define_enum_for(:min_level).with_default("None")
      should_not allow_values(nil, "no").for(:is_sticky).with_message("must be true or false")
      should_not allow_values(nil, "no").for(:is_locked).with_message("must be true or false")

      should allow_value("General").for(:category)
      should allow_value("Tags").for(:category)
      should allow_value("Bugs & Features").for(:category)
      should allow_value("general").for(:category)
      should allow_value("tags").for(:category)
      should allow_value("bugs & features").for(:category)
      should allow_value(0).for(:category)
      should allow_value(1).for(:category)
      should allow_value(2).for(:category)
      should allow_value("Q&A").for(:category)
      should allow_value("q&a").for(:category)
      should allow_value(3).for(:category)
      should allow_value("Contests").for(:category)
      should allow_value("contests").for(:category)
      should allow_value(4).for(:category)

      should allow_value("None").for(:min_level)
      should allow_value("Member").for(:min_level)
      should allow_value("Gold").for(:min_level)
      should allow_value("Builder").for(:min_level)
      should allow_value("Moderator").for(:min_level)
      should allow_value("Admin").for(:min_level)

      should allow_value("none").for(:min_level)
      should allow_value("member").for(:min_level)
      should allow_value("gold").for(:min_level)
      should allow_value("builder").for(:min_level)
      should allow_value("moderator").for(:min_level)
      should allow_value("admin").for(:min_level)

      should allow_value(0).for(:min_level)
      should allow_value(20).for(:min_level)
      should allow_value(30).for(:min_level)

      should_not allow_value("unknown").for(:min_level)
      should_not allow_value(123_456_789).for(:min_level)

      should_not allow_value("unknown").for(:category)
      should_not allow_value(123_456_789).for(:category)

      should_not allow_value("").for(:title)
      should_not allow_value(" ").for(:title)
      should_not allow_value("\u200B").for(:title)
      should validate_length_of(:title).is_at_most(200)
    end
  end
end
