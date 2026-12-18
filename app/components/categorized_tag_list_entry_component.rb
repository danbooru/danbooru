# frozen_string_literal: true

# A single tag or tree of subtags in a CategorizedTagListComponent. Used in app/views/posts/show.html.erb.
#
# This is a separate component because ViewComponent doesn't support partials.
class CategorizedTagListEntryComponent < ApplicationComponent
  # The tag is called `t` because `tag` is used by a Rails view helper method.
  attr_reader :t, :subtags, :level

  delegate :humanized_number, to: :helpers

  # @rbs tag: Tag -- The tag to render.
  # @rbs subtags: Array[[Tag, Array[untyped]]] -- An optional tree of subtags to render beneath this tag.
  # @rbs level: Integer -- The current nesting level for the tree of subtags.
  def initialize(tag, subtags = [], level: 0)
    @t = tag
    @subtags = subtags
    @level = level
  end

  def is_underused_tag?
    t.post_count <= 1 && t.general? && t.name !~ /_\((cosplay|style)\)\z/
  end
end
