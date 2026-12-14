# Type checks the files below with Steep, using the inline RBS type annotations (`#: () -> String?`) in their comments.
#
#   bundle exec rbs collection install  # Install the gems' type signatures, after changing gems.
#   bundle exec steep check
#
# Hand-written signatures for code that isn't type checked yet are in sig/.

target :app do
  check "app/logical/danbooru/url.rb", inline: true
  check "app/logical/source", inline: true
  check "config/initializers/core_extensions.rb", inline: true

  signature "sig"
end
