# frozen_string_literal: true

class AutocompleteComponent < ApplicationComponent
  extend Memoist

  attr_reader :autocomplete_service

  delegate :humanized_number, to: :helpers
  delegate :autocomplete_results, :query, :type, :metatag, :show_no_results?, to: :autocomplete_service

  #: (autocomplete_service: AutocompleteService) -> void
  def initialize(autocomplete_service:)
    @autocomplete_service = autocomplete_service
  end

  def link_to_result(result, &block)
    case result.type
    when "user", "mention"
      link_to user_path(result.id), class: "user-#{result.level} flex-grow-1", &block
    when "pool"
      link_to pool_path(result.id), class: "pool-category-#{result.category} flex-grow-1", &block
    when "emoji"
      link_to "#", class: "tag-type-#{Tag.categories.general} flex-grow-1", &block
    else
      link_to posts_path(tags: result.value), class: "tag-type-#{result.category} flex-grow-1", &block
    end
  end

  def highlight_antecedent(result)
    if result.type == "tag-word"
      highlight_matching_words(result.antecedent, query)
    elsif query.include?("*")
      highlight_wildcard_match(result.antecedent, query)
    else
      highlight_wildcard_match(result.antecedent, query + "*")
    end
  end

  def highlight_result(result)
    if metatag.present? && metatag.value.include?("*")
      highlight_wildcard_match(result.label, metatag.value)
    elsif metatag.present? && metatag.name.in?(%w[pool favgroup])
      highlight_wildcard_match(result.label, "*" + metatag.value + "*")
    elsif metatag.present? && metatag.name.in?(%w[ai unaliased])
      highlight_matching_words(result.label, metatag.value)
    elsif metatag.present?
      highlight_wildcard_match(result.label, metatag.value + "*")
    elsif result.type == "tag-word"
      highlight_matching_words(result.value, query)
    elsif result.type == "mention"
      highlight_wildcard_match(result.label, query + "*")
    elsif result.type == "emoji"
      highlight_wildcard_match(result.label, "*" + query + "*")
    elsif query.include?("*")
      highlight_wildcard_match(result.value, query)
    else
      highlight_wildcard_match(result.value, query + "*")
    end
  end

  # Highlight the words in the `target` string matching the words in the search `pattern`.
  #
  # highlight_matching_words("very_long_hair", "long_ha*") => "<span>very_</span><b>long</b><span>_</span><b>hair</b>"
  def highlight_matching_words(target, pattern)
    safe_join(Tag.split_words(target).map { |word| highlight_word(word, pattern) })
  end

  # Highlight a single word of a tag. Memoized because the same words are usually repeated in many results.
  memoize def highlight_word(word, pattern)
    highlight_wildcard_match(word, pattern_words(pattern).find { |pat| word.ilike?(pat) })
  end

  # The words in the search `pattern`, with exact words before wildcards and longer words before shorter ones.
  memoize def pattern_words(pattern)
    Tag.parse_query(pattern).sort_by { |word| [word.include?("*") ? 1 : 0, -word.size] }
  end

  # The records needed to render every emoji in the menu, so that they're only looked up once.
  memoize def dtext_references
    DText.preprocess(autocomplete_results.map(&:value))
  end

  # Highlight the parts of the `target` string that match the wildcard search `pattern`.
  #
  # highlight_wildcard_match("very_long_hair", "*long*") => "<span>very_</span><b>long</b><span>_hair</span>"
  def highlight_wildcard_match(target, pattern)
    return tag.span(target.tr("_", " ")) if !target.ilike?(pattern.to_s)

    words = pattern.scan(/\*+|(?:\\.|[^*])+/) # '*a\*b*' => ["*", 'a\*b', "*"]
    regexp = words.map do |word|
      if word.start_with?("*")
        "(.*)"
      else
        "(#{Regexp.escape(word.gsub(/\\([\\*])/, '\1'))})"
      end
    end.join
    regexp = Regexp.new(regexp, "i")
    captures = target.match(regexp).captures # "black_thighhighs" =~ /(.*)(black)(.*)/ => ["", "black", "_thighhighs"]

    captures.zip(words).map do |substring, word|
      if substring == ""
        ""
      elsif word.start_with?("*")
        tag.span(substring.tr("_", " "))
      else
        tag.b(substring.tr("_", " "))
      end
    end.join.html_safe
  end
end
