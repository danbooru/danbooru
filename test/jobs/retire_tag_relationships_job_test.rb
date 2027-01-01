require "test_helper"

class RetireTagRelationshipsJobTest < ActiveJob::TestCase
  context "RetireTagRelationshipsJob" do
    should "create a new forum topic if one doesn't already exist" do
      create(:tag_alias, created_at: 3.years.ago, antecedent_name: "0", consequent_name: "1")
      RetireTagRelationshipsJob.perform_now

      assert_equal(true, ForumTopic.exists?(title: TagRelationshipRetirementService::FORUM_TOPIC_TITLE, category: "Tags", creator: User.system, updater: User.system))
      assert_equal(true, ForumPost.exists?(body: TagRelationshipRetirementService::FORUM_TOPIC_BODY, creator: User.system, updater: User.system))
    end

    should "retire inactive gentag and artist aliases" do
      ta0 = create(:tag_alias, created_at: 3.years.ago, antecedent_name: "0", consequent_name: "artist")
      ta1 = create(:tag_alias, created_at: 3.years.ago, antecedent_name: "1", consequent_name: "general")
      ta2 = create(:tag_alias, created_at: 3.years.ago, antecedent_name: "2", consequent_name: "character")
      ta3 = create(:tag_alias, created_at: 3.years.ago, antecedent_name: "3", consequent_name: "copyright")
      ta4 = create(:tag_alias, created_at: 3.years.ago, antecedent_name: "4", consequent_name: "meta")

      as(User.system) do
        create(:post, created_at: 3.years.ago, tag_string: "art:artist")
        create(:post, created_at: 3.years.ago, tag_string: "gen:general")
        create(:post, created_at: 3.years.ago, tag_string: "char:character")
        create(:post, created_at: 3.years.ago, tag_string: "copy:copyright")
        create(:post, created_at: 3.years.ago, tag_string: "meta:meta")
      end

      RetireTagRelationshipsJob.perform_now

      assert_equal(true, ta0.reload.retired?)
      assert_equal(true, ta1.reload.retired?)
      assert_equal(false, ta2.reload.retired?)
      assert_equal(false, ta3.reload.retired?)
      assert_equal(false, ta4.reload.retired?)
    end

    should "not retire old aliases with recent posts" do
      ta0 = create(:tag_alias, created_at: 3.years.ago, antecedent_name: "0", consequent_name: "artist")
      ta1 = create(:tag_alias, created_at: 3.years.ago, antecedent_name: "1", consequent_name: "general")
      ta2 = create(:tag_alias, created_at: 3.years.ago, antecedent_name: "2", consequent_name: "character")
      ta3 = create(:tag_alias, created_at: 3.years.ago, antecedent_name: "3", consequent_name: "copyright")
      ta4 = create(:tag_alias, created_at: 3.years.ago, antecedent_name: "4", consequent_name: "meta")

      as(User.system) do
        create(:post, created_at: 1.week.ago, tag_string: "art:artist")
        create(:post, created_at: 1.week.ago, tag_string: "gen:general")
        create(:post, created_at: 1.week.ago, tag_string: "char:character")
        create(:post, created_at: 1.week.ago, tag_string: "copy:copyright")
        create(:post, created_at: 1.week.ago, tag_string: "meta:meta")
      end

      RetireTagRelationshipsJob.perform_now

      assert_equal(true, ta0.reload.retired?)
      assert_equal(false, ta1.reload.retired?)
      assert_equal(false, ta2.reload.retired?)
      assert_equal(false, ta3.reload.retired?)
      assert_equal(false, ta4.reload.retired?)
    end

    should "retire empty aliases" do
      create(:tag, name: "artist",    post_count: 0, category: Tag.categories.artist)
      create(:tag, name: "general",   post_count: 0, category: Tag.categories.general)
      create(:tag, name: "character", post_count: 0, category: Tag.categories.character)
      create(:tag, name: "copyright", post_count: 0, category: Tag.categories.copyright)
      create(:tag, name: "meta",      post_count: 0, category: Tag.categories.meta)

      ta0 = create(:tag_alias, antecedent_name: "0", consequent_name: "artist")
      ta1 = create(:tag_alias, antecedent_name: "1", consequent_name: "general")
      ta2 = create(:tag_alias, antecedent_name: "2", consequent_name: "character")
      ta3 = create(:tag_alias, antecedent_name: "3", consequent_name: "copyright")
      ta4 = create(:tag_alias, antecedent_name: "4", consequent_name: "meta")

      RetireTagRelationshipsJob.perform_now

      assert_equal(true, ta0.reload.retired?)
      assert_equal(true, ta1.reload.retired?)
      assert_equal(true, ta2.reload.retired?)
      assert_equal(true, ta3.reload.retired?)
      assert_equal(true, ta4.reload.retired?)
    end

    should "retire empty implications" do
      create(:tag, name: "artist",    post_count: 0, category: Tag.categories.artist)
      create(:tag, name: "general",   post_count: 0, category: Tag.categories.general)
      create(:tag, name: "character", post_count: 0, category: Tag.categories.character)
      create(:tag, name: "copyright", post_count: 0, category: Tag.categories.copyright)
      create(:tag, name: "meta",      post_count: 0, category: Tag.categories.meta)

      ta0 = create(:tag_implication, antecedent_name: "artist",    consequent_name: "1")
      ta1 = create(:tag_implication, antecedent_name: "general",   consequent_name: "1")
      ta2 = create(:tag_implication, antecedent_name: "character", consequent_name: "1")
      ta3 = create(:tag_implication, antecedent_name: "copyright", consequent_name: "1")
      ta4 = create(:tag_implication, antecedent_name: "meta",      consequent_name: "1")

      RetireTagRelationshipsJob.perform_now

      assert_equal(true, ta0.reload.retired?)
      assert_equal(true, ta1.reload.retired?)
      assert_equal(true, ta2.reload.retired?)
      assert_equal(true, ta3.reload.retired?)
      assert_equal(true, ta4.reload.retired?)
    end

    should "list the retired aliases and implications in one forum post" do
      create(:tag, name: "empty", post_count: 0)
      create(:tag_alias, antecedent_name: "old", consequent_name: "empty")
      create(:tag_implication, antecedent_name: "empty", consequent_name: "parent")

      RetireTagRelationshipsJob.perform_now

      assert_equal([
        TagRelationshipRetirementService::FORUM_TOPIC_BODY,
        "The tag alias [[old]] -> [[empty]] has been retired.\r\nThe tag implication [[empty]] -> [[parent]] has been retired.",
      ], ForumPost.order(:id).pluck(:body))
    end

    should "not retire anything without listing it if the job is interrupted" do
      create(:tag, name: "empty", post_count: 0)
      create(:tag_alias, antecedent_name: "old", consequent_name: "empty")
      create(:tag_implication, antecedent_name: "empty", consequent_name: "parent")
      TagImplication.any_instance.stubs(:update!).raises(ApplicationJob::JobTimeoutError)

      assert_raises(ApplicationJob::JobTimeoutError) { RetireTagRelationshipsJob.perform_now }
      TagImplication.any_instance.unstub(:update!)
      RetireTagRelationshipsJob.perform_now

      assert_equal([
        TagRelationshipRetirementService::FORUM_TOPIC_BODY,
        "The tag alias [[old]] -> [[empty]] has been retired.\r\nThe tag implication [[empty]] -> [[parent]] has been retired.",
      ], ForumPost.order(:id).pluck(:body))
    end

    should "split the list into multiple forum posts if it's too long for one" do
      new_name = "b" * TagNameValidator::MAX_TAG_LENGTH
      old_names = 520.times.map { |n| n.to_s.ljust(TagNameValidator::MAX_TAG_LENGTH, "a") }
      Tag.insert_all!([new_name, *old_names].map { |name| { name: name, post_count: 0 } }) # rubocop:disable Rails/SkipsModelValidations
      TagAlias.insert_all!(old_names.map { |name| { antecedent_name: name, consequent_name: new_name, creator_id: User.system.id, status: "active" } }) # rubocop:disable Rails/SkipsModelValidations

      RetireTagRelationshipsJob.perform_now

      posts = ForumPost.where.not(body: TagRelationshipRetirementService::FORUM_TOPIC_BODY).order(:id)
      messages = old_names.sort.map { |name| "The tag alias [[#{name}]] -> [[#{new_name}]] has been retired." }
      assert_equal(520, TagAlias.retired.count)
      assert_equal([518, 2], posts.map { |post| post.body.lines.size })
      assert_equal(messages, posts.flat_map { |post| post.body.lines(chomp: true) })
      assert_equal(true, posts.all? { |post| post.body.length <= ForumPost::MAX_BODY_LENGTH })
    end

    should "only announce each retired alias once if the job runs twice" do
      create(:tag, name: "empty", post_count: 0)
      tag_alias = create(:tag_alias, antecedent_name: "old", consequent_name: "empty")

      RetireTagRelationshipsJob.perform_now
      RetireTagRelationshipsJob.perform_now

      assert_equal(true, tag_alias.reload.retired?)
      assert_equal(1, ForumPost.where(body: "The tag alias [[old]] -> [[empty]] has been retired.").count)
    end
  end
end
