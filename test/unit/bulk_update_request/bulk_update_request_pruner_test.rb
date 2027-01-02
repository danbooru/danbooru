require "test_helper"

class BulkUpdateRequest::PrunerTest < ActiveSupport::TestCase
  context "#warn_old" do
    should "update the forum topic for a bulk update request" do
      bur = create(:bulk_update_request, status: "pending", created_at: (BulkUpdateRequest::Pruner::EXPIRATION_PERIOD - 1.day).ago)

      BulkUpdateRequest::Pruner.warn_old
      assert_equal("pending", bur.reload.status)
      assert_match(/pending automatic rejection/, ForumPost.last.body)
    end

    should "only warn about a request once" do
      bur = create(:bulk_update_request, status: "pending", created_at: (BulkUpdateRequest::Pruner::EXPIRATION_PERIOD - 1.day).ago)

      BulkUpdateRequest::Pruner.warn_old
      BulkUpdateRequest::Pruner.warn_old

      assert_equal(1, bur.forum_topic.forum_posts.where_like(:body, "*pending automatic rejection in 5 days*").count)
    end

    should "ignore requests whose forum topic is missing" do
      bur = create(:bulk_update_request, status: "pending", created_at: (BulkUpdateRequest::Pruner::EXPIRATION_PERIOD - 1.day).ago)
      bur.update!(forum_topic: nil, forum_post: nil)

      assert_no_difference("ForumPost.count") { BulkUpdateRequest::Pruner.warn_old }
      assert_equal("pending", bur.reload.status)
    end

    should "not warn about requests that are newer, already expired, or no longer pending" do
      new_bur = create(:bulk_update_request, status: "pending", created_at: (BulkUpdateRequest::Pruner::EXPIRATION_PERIOD - 6.days).ago)
      expired_bur = create(:bulk_update_request, status: "pending", created_at: (BulkUpdateRequest::Pruner::EXPIRATION_PERIOD + 1.day).ago)
      rejected_bur = create(:bulk_update_request, status: "rejected", created_at: (BulkUpdateRequest::Pruner::EXPIRATION_PERIOD - 1.day).ago)

      BulkUpdateRequest::Pruner.warn_old

      assert_equal(1, new_bur.forum_topic.forum_posts.count)
      assert_equal(1, expired_bur.forum_topic.forum_posts.count)
      assert_equal(1, rejected_bur.forum_topic.forum_posts.count)
    end

    should "warn once about each request in the same forum topic" do
      topic = create(:forum_topic)
      created_at = (BulkUpdateRequest::Pruner::EXPIRATION_PERIOD - 1.day).ago
      bur1 = create(:bulk_update_request, forum_topic: topic, script: "create alias aaa -> bbb", created_at: created_at)
      bur2 = create(:bulk_update_request, forum_topic: topic, script: "create alias ccc -> ddd", created_at: created_at)

      2.times { BulkUpdateRequest::Pruner.warn_old }
      warnings = topic.forum_posts.where("forum_posts.body LIKE ?", "%pending automatic rejection%").order(:id).pluck(:body)

      assert_equal(2, warnings.size)
      assert_match(/bulk update request ##{bur1.id}"/, warnings.first)
      assert_match(/bulk update request ##{bur2.id}"/, warnings.second)
    end
  end

  context "#reject_expired" do
    should "reject the bulk update request" do
      bur = create(:bulk_update_request, status: "pending", created_at: (BulkUpdateRequest::Pruner::EXPIRATION_PERIOD + 1.day).ago)

      BulkUpdateRequest::Pruner.reject_expired
      assert_equal("rejected", bur.reload.status)
      assert_match(/rejected because it was not approved within \d+ days/, ForumPost.second.body)
    end

    should "reject requests whose forum topic is missing" do
      bur = create(:bulk_update_request, status: "pending", created_at: (BulkUpdateRequest::Pruner::EXPIRATION_PERIOD + 1.day).ago)
      bur.update!(forum_topic: nil, forum_post: nil)

      assert_no_difference("ForumPost.count") { BulkUpdateRequest::Pruner.reject_expired }
      assert_equal("rejected", bur.reload.status)
    end

    should "not reject requests that are newer or already approved" do
      new_bur = create(:bulk_update_request, status: "pending", created_at: (BulkUpdateRequest::Pruner::EXPIRATION_PERIOD - 1.day).ago)
      approved_bur = create(:bulk_update_request, status: "approved", created_at: (BulkUpdateRequest::Pruner::EXPIRATION_PERIOD + 1.day).ago)

      BulkUpdateRequest::Pruner.reject_expired

      assert_equal("pending", new_bur.reload.status)
      assert_equal("approved", approved_bur.reload.status)
      assert_equal(1, new_bur.forum_topic.forum_posts.count)
      assert_equal(1, approved_bur.forum_topic.forum_posts.count)
    end

    should "not reject a request that was approved after the expired requests were loaded" do
      bur = create(:bulk_update_request, status: "approved", created_at: (BulkUpdateRequest::Pruner::EXPIRATION_PERIOD + 1.day).ago)
      BulkUpdateRequest::Pruner.stubs(:expired_requests).returns(BulkUpdateRequest.where(id: bur.id))

      BulkUpdateRequest::Pruner.reject_expired
      assert_equal("approved", bur.reload.status)
      assert_equal(1, bur.forum_topic.forum_posts.count)
    end

    should "only post in the topic once if the job runs twice" do
      bur = create(:bulk_update_request, status: "pending", created_at: (BulkUpdateRequest::Pruner::EXPIRATION_PERIOD + 1.day).ago)

      PruneBulkUpdateRequestsJob.perform_now
      PruneBulkUpdateRequestsJob.perform_now

      assert_equal("rejected", bur.reload.status)
      assert_equal(1, bur.forum_topic.forum_posts.where_like(:body, "*rejected because it was not approved within*").count)
    end
  end
end
