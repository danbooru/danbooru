# Define cronjobs using the clockwork gem; see https://github.com/Rykian/clockwork.
# Use `bin/rails danbooru:cron` to start the cron process.
#
# See also `app/logical/danbooru_maintenance.rb`.

module Clockwork
  # Run jobs in the app's time zone instead of the server's. This must come before the jobs are defined.
  configure do |config|
    config[:tz] = Rails.configuration.time_zone
  end

  # Touch a heartbeat file every minute so that health checks can tell we're alive and processing cronjobs.
  every(1.minute, "heartbeat") do
    File.write("tmp/danbooru-cron-heartbeat.txt", Time.now.utc.to_s + "\n")
  end

  every(30.minutes, "half_hourly", at: ["**:00", "**:30"]) do
    DanbooruMaintenance.half_hourly
  end

  every(1.hour, "hourly", at: "**:00") do
    DanbooruMaintenance.hourly
  end

  every(1.day, "daily", at: "00:00") do
    DanbooruMaintenance.daily
  end

  every(1.week, "weekly", at: "Sunday 00:00") do
    DanbooruMaintenance.weekly
  end

  # Check daily instead of using `every(1.month)`, which forgets its last run when the cron container restarts, so it
  # could run on any day of the month.
  every(1.day, "monthly", at: "00:00", if: ->(t) { t.day == 1 }) do
    DanbooruMaintenance.monthly
  end
end
