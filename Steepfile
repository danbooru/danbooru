# Type checks the files below with Steep, using the inline RBS type annotations (`#: () -> String?`) in their comments.
#
#   bundle exec rbs collection install  # Install the gems' type signatures, after changing gems.
#   bundle exec steep check
#
# Hand-written signatures for code that isn't type checked yet are in sig/.

target :app do
  check(
    "app/logical/danbooru/url.rb",
    "app/logical/source/extractor.rb",
    "app/logical/source/extractor/apple_music.rb",
    "app/logical/source/extractor/minitokyo.rb",
    "app/logical/source/extractor/zerochan.rb",
    "app/logical/source/site.rb",
    "app/logical/source/url.rb",
    "app/logical/source/url/apple_music.rb",
    "app/logical/source/url/minitokyo.rb",
    "app/logical/source/url/zerochan.rb",
    "config/initializers/core_extensions.rb",
    inline: true,
  )

  signature "sig"
end
