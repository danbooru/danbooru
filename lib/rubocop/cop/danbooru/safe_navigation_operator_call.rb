# frozen_string_literal: true

module RuboCop
  module Cop
    module Danbooru
      # Don't call operator methods with the safe navigation operator, which is hard to read.
      #
      # @example
      #   # bad
      #   element&.[](:class)
      #   hash&.[](:key)
      #
      #   # good
      #   element&.attr(:class)
      #   hash&.dig(:key)
      class SafeNavigationOperatorCall < Base
        MSG = "Don't call `%<operator>s` with `&.`. Call a named method like `dig` or `attr` instead, or check for nil first."

        def on_csend(node)
          return unless node.operator_method?

          add_offense(node.loc.dot.join(node.loc.selector), message: format(MSG, operator: node.method_name))
        end
      end
    end
  end
end
