# frozen_string_literal: true

module Danbooru
  module Helpers
    module_function
    extend ActionView::Helpers::DateHelper

    def time_from_ms_since_epoch(milliseconds)
      return unless milliseconds.present?
      seconds, milliseconds = milliseconds.to_i.divmod(1000)
      Time.at(seconds, milliseconds, :millisecond).utc
    end

    # @rbs seconds: untyped -- The duration in seconds, as a number or an ActiveSupport::Duration.
    # @rbs return: String -- The duration as `H:MM:SS` or `M:SS`, e.g. `1:02:03`.
    def duration_to_hhmmss(seconds)
      hh = seconds.div(1.hour)
      mm = (seconds.seconds - hh.hours.seconds).div(1.minute)
      ss = "%.2d" % (seconds % 1.minute)

      if seconds >= 1.hour
        "#{hh}:#{mm}:#{ss}"
      elsif seconds >= 1.second
        "#{mm}:#{ss}"
      else
        "0:01"
      end
    end

    # @rbs seconds: untyped -- The duration in seconds, as a number or an ActiveSupport::Duration.
    # @rbs return: String -- The duration with milliseconds, e.g. `1:02:03.250`.
    def duration_to_hhmmssms(seconds)
      seconds = seconds.round(3)
      hh = seconds.div(1.hour).to_s
      mm = seconds.div(1.minute).to_s
      ss = "%.2d" % (seconds % 1.minute)
      ms = ("%.3f" % (seconds % 1.second)).delete_prefix("0.")

      if seconds >= 1.hour
        mm = "%.2d" % (seconds % 1.hour).div(1.minute)
        "#{hh}:#{mm}:#{ss}.#{ms}"
      else
        "#{mm}:#{ss}.#{ms}"
      end
    end
  end
end
