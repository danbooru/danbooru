require "test_helper"

class ApproverPrunerTest < ActiveSupport::TestCase
  # Run the cron jobs due between two times. Pass UTC times, like Clockwork does in production, not `Time.current`.
  def run_cron(from, to)
    (from.to_i..to.to_i).step(1.hour.to_i) do |timestamp|
      time = Time.at(timestamp).utc

      @events.select { |event| event.run_now?(time) }.each do |event|
        travel_to(time) do
          event.run(time)
          perform_enqueued_jobs
        end
      end
    end
  end

  context "ApproverPruner" do
    setup do
      Danbooru.config.stubs(:approver_pruning_enabled?).returns(true)
      @approver = create(:approver)
    end

    should "demote inactive approvers who have received a warning dmail" do
      travel_to(Date.parse("2020-01-20")) { ApproverPruner.dmail_inactive_approvers! }

      travel_to(Date.parse("2020-02-01")) do
        assert_equal([@approver.id], ApproverPruner.warned_inactive_approvers.map(&:id))
        assert_nothing_raised { ApproverPruner.prune! }
      end

      assert_equal(User::Levels::CONTRIBUTOR, @approver.reload.level)
      assert_equal(2, @approver.dmails.received.count)
      assert_equal("Approver inactivity", @approver.dmails.received.first.title)
    end

    # @see https://github.com/danbooru/danbooru/issues/5435
    should "not demote inactive approvers who have not received a warning dmail" do
      assert_equal([@approver.id], ApproverPruner.inactive_approvers.map(&:id))
      assert_equal([], ApproverPruner.warned_inactive_approvers.map(&:id))

      assert_nothing_raised { ApproverPruner.prune! }
      assert_equal(User::Levels::APPROVER, @approver.reload.level)
      assert_equal(0, @approver.dmails.received.count)
    end

    should "not demote inactive approvers who were warned less than a week ago" do
      travel_to(Date.parse("2020-01-20")) { ApproverPruner.dmail_inactive_approvers! }

      travel_to(Date.parse("2020-01-24")) do # only 4 days after the warning
        assert_equal([], ApproverPruner.warned_inactive_approvers.map(&:id))
        assert_nothing_raised { ApproverPruner.prune! }
      end

      assert_equal(User::Levels::APPROVER, @approver.reload.level)
      assert_equal(1, @approver.dmails.received.count)
    end

    should "demote inactive approvers who were warned a week or more ago" do
      travel_to(Date.parse("2020-01-20")) { ApproverPruner.dmail_inactive_approvers! }

      travel_to(Date.parse("2020-01-27")) do # exactly a week after the warning
        assert_equal([@approver.id], ApproverPruner.warned_inactive_approvers.map(&:id))
        assert_nothing_raised { ApproverPruner.prune! }
      end

      assert_equal(User::Levels::CONTRIBUTOR, @approver.reload.level)
    end

    should "not demote inactive approvers based on a warning dmail from a past cycle" do
      # The approver went inactive and was warned once, 2 years before the
      # current cycle below, but became active again afterwards and was never
      # demoted. Now they've gone inactive a second time; the old warning
      # shouldn't count towards this new cycle.
      travel_to(Date.parse("2018-01-20")) { ApproverPruner.dmail_inactive_approvers! }

      travel_to(Date.parse("2020-01-15")) do
        assert_equal([@approver.id], ApproverPruner.inactive_approvers.map(&:id))
        assert_equal([], ApproverPruner.warned_inactive_approvers.map(&:id))
        assert_nothing_raised { ApproverPruner.prune! }
      end
      assert_equal(User::Levels::APPROVER, @approver.reload.level)

      # Once they receive a fresh warning for the current cycle, demotion proceeds as normal.
      travel_to(Date.parse("2020-01-20")) { ApproverPruner.dmail_inactive_approvers! }

      travel_to(Date.parse("2020-01-27")) do
        assert_equal([@approver.id], ApproverPruner.warned_inactive_approvers.map(&:id))
        assert_nothing_raised { ApproverPruner.prune! }
      end

      assert_equal(User::Levels::CONTRIBUTOR, @approver.reload.level)
    end

    should "not demote active approvers" do
      posts = create_list(:pending_post, ApproverPruner::MINIMUM_APPROVALS)
      posts.each { |post| create(:post_approval, post: post, user: @approver) }

      assert_equal([], ApproverPruner.inactive_approvers.map(&:id))

      # The approvals are too old to count now.
      travel(ApproverPruner::APPROVAL_PERIOD + 1.day)
      assert_equal([@approver.id], ApproverPruner.inactive_approvers.map(&:id))
    end

    should "not demote recently promoted approvers" do
      as(create(:admin_user)) do
        @user = create(:user)
        @user.promote_to!(User::Levels::APPROVER)
      end

      assert_not_includes(ApproverPruner.inactive_approvers.map(&:id), @user.id)
    end

    should "dmail inactive approvers" do
      travel_to(Date.parse("2020-01-20")) do
        ApproverPruner.dmail_inactive_approvers!
      end

      assert_equal("You will lose approval privileges soon", @approver.dmails.received.last.title)
    end

    should "not dmail inactive approvers twice if the job runs again on the same day" do
      travel_to(Time.zone.parse("2020-01-19 00:00")) { ApproverPruner.dmail_inactive_approvers! }
      travel_to(Time.zone.parse("2020-01-19 05:00")) { ApproverPruner.dmail_inactive_approvers! }
      assert_equal(1, @approver.dmails.received.count)

      travel_to(Time.zone.parse("2020-01-26 00:00")) { ApproverPruner.dmail_inactive_approvers! }
      assert_equal(2, @approver.dmails.received.count)
    end

    should "only notify demoted approvers once if the job runs twice" do
      travel_to(Time.zone.parse("2020-01-20")) { ApproverPruner.dmail_inactive_approvers! }

      travel_to(Time.zone.parse("2020-02-01")) do
        PruneApproversJob.perform_now
        PruneApproversJob.perform_now
      end

      assert_equal(User::Levels::CONTRIBUTOR, @approver.reload.level)
      assert_equal(["Lost approval privileges"], @approver.feedback.pluck(:body))
      assert_equal(1, @approver.dmails.received.where(title: "Approver inactivity").count)
    end

    should "dmail inactive approvers even if another user sent them a dmail with the same title" do
      travel_to(Time.zone.parse("2020-01-19 00:00")) do
        create(:dmail, from: create(:user), to: @approver, owner: @approver, title: ApproverPruner::WARNING_TITLE)
        ApproverPruner.dmail_inactive_approvers!
      end

      assert_equal(1, @approver.dmails.received.where(from: User.system).count)
    end

    should "not demote inactive approvers if the config option is disabled" do
      travel_to(Date.parse("2020-01-20")) { ApproverPruner.dmail_inactive_approvers! }
      Danbooru.config.stubs(:approver_pruning_enabled?).returns(false)

      travel_to(Date.parse("2020-02-01")) do
        assert_equal([@approver.id], ApproverPruner.warned_inactive_approvers.map(&:id))
        assert_nothing_raised { ApproverPruner.prune! }
      end

      assert_equal(User::Levels::APPROVER, @approver.reload.level)
      assert_equal(1, @approver.dmails.received.count)
    end

    should "not dmail inactive approvers if the config option is disabled" do
      Danbooru.config.stubs(:approver_pruning_enabled?).returns(false)

      travel_to(Date.parse("2020-01-20")) do
        assert_equal([@approver.id], ApproverPruner.inactive_approvers.map(&:id))
        ApproverPruner.dmail_inactive_approvers!
      end

      assert_equal(0, @approver.dmails.received.count)
    end

    context "when run by cron" do
      setup do
        @events = Clockwork.manager.instance_variable_get(:@events).select { |event| event.to_s.in?(%w[weekly monthly]) }

        # Simulate the cron container restarting, which makes Clockwork forget when the jobs last ran.
        @events.each { |event| event.instance_variable_set(:@last, nil) }
      end

      should "warn inactive approvers with the number of days left until the first of the month" do
        run_cron(Time.utc(2026, 11, 29), Time.utc(2026, 11, 29, 23))

        assert_equal(1, @approver.dmails.received.count)
        assert_match(/You will lose your approval privileges in 2 days unless/, @approver.dmails.received.first.body)
      end

      should "not warn inactive approvers on the day they're demoted when the first of the month is a Sunday" do
        run_cron(Time.utc(2026, 10, 18), Time.utc(2026, 11, 1, 23))

        dmails = @approver.dmails.received.reorder(:id)
        assert_equal([ApproverPruner::WARNING_TITLE, ApproverPruner::WARNING_TITLE, "Approver inactivity"], dmails.map(&:title))
        assert_match(/in 14 days unless/, dmails.first.body)
        assert_match(/in 7 days unless/, dmails.second.body)
        assert_equal(User::Levels::CONTRIBUTOR, @approver.reload.level)
      end

      # @see https://github.com/danbooru/danbooru/issues/5435
      should "not demote inactive approvers before the first of the month in the app's time zone" do
        run_cron(Time.utc(2020, 1, 15), Time.utc(2020, 2, 1, 4)) # 11 PM Eastern on January 31st
        assert_equal(User::Levels::APPROVER, @approver.reload.level)

        run_cron(Time.utc(2020, 2, 1, 5), Time.utc(2020, 2, 1, 5)) # midnight Eastern on February 1st
        assert_equal(User::Levels::CONTRIBUTOR, @approver.reload.level)
      end
    end
  end
end
