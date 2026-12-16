require "test_helper"

class DmailExpiringApiKeysJobTest < ActiveJob::TestCase
  def reminders
    Dmail.where(title: ApiKey::EXPIRATION_REMINDER_TITLE)
  end

  context "DmailExpiringApiKeysJob" do
    setup do
      travel_to(Time.zone.parse("2026-01-10 00:00"))
      @user = create(:user)
    end

    should "send each user one dmail listing their keys that expire in the next week or expired in the last month" do
      expiring = create(:api_key, user: @user, expires_at: 3.days.from_now)
      inactive = create(:api_key, user: @user, created_at: 2.years.ago, last_used_at: 1.year.ago + 3.days)
      expired = create(:api_key, user: @user, expires_at: 1.week.ago)
      create(:api_key, user: @user, expires_at: 10.days.from_now)
      create(:api_key, user: @user, expires_at: 2.months.ago)
      create(:api_key, user: @user, created_at: 2.years.ago, last_used_at: 2.years.ago)
      create(:api_key, user: @user, created_at: 3.days.ago)
      other_user_key = create(:api_key, expires_at: 3.days.from_now)

      assert_difference(-> { reminders.count }, 2) do
        DmailExpiringApiKeysJob.perform_now
      end

      assert_equal(<<~EOS.chomp, reminders.find_by!(owner: @user).body)
        These API keys are expiring soon or have expired. Apps and scripts using them will stop working when they expire.

        * #{expired.masked_key} expired on 2026-01-03.
        * #{expiring.masked_key} will expire on 2026-01-13.
        * #{inactive.masked_key} will expire on 2026-01-13, because it hasn't been used since 2025-01-13.

        To make a new key, go to "your API keys":/users/#{@user.id}/api_keys.
      EOS
      assert_includes(reminders.find_by!(owner: other_user_key.user).body, other_user_key.masked_key)
    end

    should "only list each key once" do
      first = create(:api_key, user: @user, expires_at: 3.days.from_now)
      DmailExpiringApiKeysJob.perform_now

      travel 1.day
      second = create(:api_key, user: @user, expires_at: 3.days.from_now)

      assert_difference(-> { reminders.count }, 1) do
        DmailExpiringApiKeysJob.perform_now
        DmailExpiringApiKeysJob.perform_now
      end

      assert_includes(reminders.last.body, second.masked_key)
      assert_not_includes(reminders.last.body, first.masked_key)
    end

    should "not list a key with an expiration date again when it's used after the reminder" do
      api_key = create(:api_key, user: @user, expires_at: 3.days.from_now, last_used_at: 1.day.ago)
      DmailExpiringApiKeysJob.perform_now

      travel 1.day
      api_key.update!(last_used_at: Time.zone.now)

      assert_no_difference(-> { reminders.count }) do
        DmailExpiringApiKeysJob.perform_now
      end
    end

    should "list a key again if it was used after the last reminder" do
      api_key = create(:api_key, user: @user, created_at: 2.years.ago, last_used_at: 1.year.ago + 3.days)
      DmailExpiringApiKeysJob.perform_now

      travel 1.day
      api_key.update!(last_used_at: Time.zone.now)
      travel 1.year - 3.days

      assert_difference(-> { reminders.count }, 1) do
        DmailExpiringApiKeysJob.perform_now
      end
    end
  end
end
