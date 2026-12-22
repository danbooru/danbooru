require "test_helper"

class ApplicationRecordTest < ActiveSupport::TestCase
  setup do
    @tags = create_list(:tag, 3, post_count: 1)
  end

  context "ApplicationRecord#parallel_find_each" do
    context "in threaded mode" do
      should "set CurrentUser correctly" do
        @user1 = create(:user)
        @user2 = create(:user)

        as(@user1) do
          Tag.parallel_find_each do
            assert_equal(@user1, CurrentUser.user)

            as(@user2) do
              assert_equal(@user2, CurrentUser.user)
            end

            assert_equal(@user1, CurrentUser.user)
          end
        end
      end
    end
  end

  context "ApplicationRecord#paginated_search" do
    setup do
      @user = create(:user)
    end

    should "allow up to 1000 results per page by default" do
      assert_equal(1000, as(@user) { Tag.paginated_search(ActionController::Parameters.new, limit: 5000).records_per_page })
    end

    should "allow up to 1000 results per page for sitemaps" do
      assert_equal(1000, as(@user) { Tag.paginated_search(ActionController::Parameters.new(format: "sitemap"), limit: 50_000).records_per_page })
    end

    should "not allow more than max_limit results per page" do
      assert_equal(2, as(@user) { Tag.paginated_search(ActionController::Parameters.new, limit: 5, max_limit: 2).records_per_page })
      assert_equal(2, as(@user) { Tag.paginated_search(ActionController::Parameters.new, limit: 5, max_limit: 2).size })
    end
  end

  context "ApplicationRecord#destroy_duplicates!" do
    should "destroy all duplicates" do
      @post1 = create(:post, score: 42)
      @post2 = create(:post, score: 42)
      @post3 = create(:post, score: 42)
      @post4 = create(:post, score: 23)

      Post.destroy_duplicates!(:score)

      assert_equal(true,  Post.exists?(@post1.id))
      assert_equal(false, Post.exists?(@post2.id))
      assert_equal(false, Post.exists?(@post3.id))
      assert_equal(true,  Post.exists?(@post4.id))
    end
  end

  context "ApplicationRecord.with_timeout" do
    should "run the query with the given timeout, then restore the previous timeout" do
      old_timeout = ApplicationRecord.connection.select_value("SHOW statement_timeout")
      timeout = ApplicationRecord.with_timeout(1234) { ApplicationRecord.connection.select_value("SHOW statement_timeout") }

      assert_equal("1234ms", timeout)
      assert_equal(old_timeout, ApplicationRecord.connection.select_value("SHOW statement_timeout"))
    end

    should "return the default value if the query times out" do
      assert_equal([], ApplicationRecord.with_timeout(10, []) { ApplicationRecord.connection.select_value("SELECT pg_sleep(1)") })
    end

    should "return nil if the query times out and the default value is nil" do
      assert_nil(ApplicationRecord.with_timeout(10, nil) { ApplicationRecord.connection.select_value("SELECT pg_sleep(1)") })
    end

    should "raise if the query times out and there's no default value" do
      assert_raises(ActiveRecord::QueryCanceled) do
        ApplicationRecord.with_timeout(10) { ApplicationRecord.connection.select_value("SELECT pg_sleep(1)") }
      end
    end

    should "raise errors other than timeouts" do
      error = assert_raises(ActiveRecord::StatementInvalid) do
        ApplicationRecord.with_timeout(30_000, []) { ApplicationRecord.connection.select_value("SELECT 1/0") }
      end

      assert_kind_of(PG::DivisionByZero, error.cause)
    end
  end

  context "ApplicationRecord.visible" do
    should "return the records the policy allows the user to see" do
      TagPolicy.any_instance.stubs(:visible).returns(Tag.where(id: @tags.first.id))

      assert_equal([@tags.first], Tag.visible(User.anonymous).to_a)
    end

    should "raise an error for a model without a policy" do
      assert_raises(Pundit::NotDefinedError) { GoodJob::Job.visible(User.anonymous) }
    end

    should "apply the policy to the current scope" do
      ip_ban = create(:ip_ban)

      assert_equal([], IpBan.where(id: ip_ban.id).visible(create(:user)).to_a)
      assert_equal([ip_ban], IpBan.where(id: ip_ban.id).visible(create(:moderator_user)).to_a)
    end
  end

  context "ApplicationRecord.async_query" do
    should "return the result of the query" do
      assert_equal(@tags.size, ApplicationRecord.async_query { Tag.count }.value!)
    end

    should "return the default value if the query times out" do
      assert_equal([], ApplicationRecord.async_query(timeout: 10, default: []) { ApplicationRecord.connection.select_value("SELECT pg_sleep(1)") }.value!)
    end

    should "raise if the query times out and there's no default value" do
      assert_raises(ActiveRecord::QueryCanceled) do
        ApplicationRecord.async_query(timeout: 10) { ApplicationRecord.connection.select_value("SELECT pg_sleep(1)") }.value!
      end
    end

    should "return the default value if no database connection is available" do
      ApplicationRecord.stubs(:with_connection).raises(ActiveRecord::ConnectionTimeoutError)

      assert_equal([], ApplicationRecord.async_query(default: []) { Tag.count }.value!)
    end
  end
end
