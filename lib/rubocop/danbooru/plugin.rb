# frozen_string_literal: true

require "lint_roller"

module RuboCop
  module Danbooru
    # Loads the custom cops in lib/rubocop/cop/danbooru, with their default config in config.yml.
    class Plugin < LintRoller::Plugin
      def about
        LintRoller::About.new(
          name: "rubocop-danbooru",
          version: "1.0.0",
          description: "Custom cops for the rules in CONTRIBUTING.md.",
        )
      end

      def supported?(context)
        context.engine == :rubocop
      end

      def rules(_context)
        Dir[File.join(__dir__, "../cop/danbooru/*.rb")].each { |file| require file }

        LintRoller::Rules.new(type: :path, config_format: :rubocop, value: Pathname.new(__dir__).join("config.yml"))
      end
    end
  end
end
