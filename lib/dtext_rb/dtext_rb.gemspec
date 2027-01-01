# frozen_string_literal: true

require_relative "lib/dtext/version"

Gem::Specification.new do |spec|
  spec.name = "dtext_rb"
  spec.version = DTextParser::VERSION
  spec.authors = ["r888888888", "evazion"]
  spec.email = ["noizave@gmail.com"]

  spec.summary = "Danbooru DText Parser"
  spec.homepage = "https://github.com/danbooru/dtext_rb"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 4.0"
  spec.extensions = ["ext/dtext/extconf.rb"]

  spec.metadata["homepage_uri"] = spec.homepage
  spec.metadata["source_code_uri"] = spec.homepage
  spec.metadata["rubygems_mfa_required"] = "true"

  spec.files = %w[
    lib/dtext.rb
    lib/dtext/dtext.so
    lib/dtext/ruby.rb
    lib/dtext/version.rb
  ]
end
