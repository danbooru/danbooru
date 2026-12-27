# frozen_string_literal: true

module Danbooru
  # Parses and sanitizes HTML. Raises a `Danbooru::HTML::Error` if the HTML exceeds one of Nokogiri's limits, instead of
  # a generic ArgumentError.
  class HTML
    class Error < StandardError; end

    # Parse an entire HTML page.
    #
    # @rbs html: String -- The HTML to parse.
    # @rbs return: Nokogiri::HTML5::Document
    # @raise [Error] If the HTML is nested too deeply, has too many unclosed tags, or an element has too many attributes.
    def self.parse_document!(html)
      translate_errors { Nokogiri::HTML5.parse(html) }
    end

    # Parse a snippet of HTML.
    #
    # @rbs html: String -- The HTML to parse.
    # @rbs max_errors: Integer -- The max number of parse errors to record, or -1 for no limit.
    # @rbs max_tree_depth: Integer -- The max depth of the HTML tree, or -1 for no limit.
    # @rbs return: Nokogiri::HTML5::DocumentFragment
    # @raise [Error] If the HTML is nested too deeply, has too many unclosed tags, or an element has too many attributes.
    def self.parse_fragment!(html, max_errors: Nokogiri::Gumbo::DEFAULT_MAX_ERRORS, max_tree_depth: Nokogiri::Gumbo::DEFAULT_MAX_TREE_DEPTH)
      translate_errors { Nokogiri::HTML5.fragment(html, max_errors:, max_tree_depth:) }
    end

    # Sanitize a string of HTML with the Sanitize gem.
    #
    # @rbs html: String? -- The HTML to sanitize.
    # @rbs options: Hash[Symbol, untyped] -- The options for `Sanitize.clean`.
    # @rbs return: String -- The sanitized HTML.
    # @raise [Error] If the HTML is nested too deeply, has too many unclosed tags, or an element has too many attributes.
    def self.sanitize!(html, options)
      translate_errors { Sanitize.clean(html, options) }
    end

    # Convert Nokogiri's parse errors to a `Danbooru::HTML::Error`.
    #
    # @rbs [T] () { () -> T } -> T
    private_class_method def self.translate_errors
      yield
    rescue ArgumentError => e
      case e.message
      when /Document tree depth limit exceeded/
        raise Error, "HTML is nested too deeply"
      when /Attributes per element limit exceeded/
        raise Error, "HTML element has too many attributes"
      when /Cloned formatting elements limit exceeded/
        raise Error, "HTML has too many unclosed tags"
      else
        raise
      end
    end
  end
end
