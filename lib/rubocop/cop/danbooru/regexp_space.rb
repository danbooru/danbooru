# frozen_string_literal: true

module RuboCop
  module Cop
    module Danbooru
      # Use `[[:space:]]` instead of `\s` in regexes. `\s` only matches ASCII whitespace, so it misses Unicode spaces
      # like U+3000 and U+00A0. See CONTRIBUTING.md.
      #
      # @example
      #   # bad
      #   text.split(/\s+/)
      #   name[/\A\S+\z/]
      #   text[/[\s,]+/]
      #
      #   # good
      #   text.split(/[[:space:]]+/)
      #   name[/\A[^[:space:]]+\z/]
      #   text[/[[:space:],]+/]
      class RegexpSpace < Base
        SPACE_MSG = "Use `[[:space:]]` instead of `\\s` (or `[:space:]` inside a character class). `\\s` doesn't match Unicode spaces. See CONTRIBUTING.md."
        NON_SPACE_MSG = "Use `[^[:space:]]` instead of `\\S` (or a negated class with `[:space:]`). `\\S` matches Unicode spaces. See CONTRIBUTING.md."

        # Matches `\s` or `\S` after an even number of backslashes, so `\\s` (a literal backslash and `s`) doesn't match.
        PATTERN = /(?<!\\)(?:\\\\)*\K\\[sS]/

        def on_regexp(node)
          node.children.select(&:str_type?).each do |str|
            str.source.to_enum(:scan, PATTERN).each do
              match = Regexp.last_match
              range = str.source_range.adjust(begin_pos: match.begin(0)).resize(2)
              add_offense(range, message: (match[0] == "\\s") ? SPACE_MSG : NON_SPACE_MSG)
            end
          end
        end
      end
    end
  end
end
