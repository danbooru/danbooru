# frozen_string_literal: true

# A new feature that users can turn on or off in the Beta tab of their settings, to help test it before it's enabled for
# everyone. Beta features are stored in a `beta_feature_<name>` cookie instead of the database, so they're easy to
# remove once the feature is finished.
#
# Each feature is released to a stage, which comes from `Rails.env`: either testbooru, betabooru, or production.
#
# | released_to  | testbooru     | betabooru     | production     |
# |--------------|---------------|---------------|----------------|
# | "testbooru"  | on by default | hidden        | hidden         |
# | "betabooru"  | on by default | on by default | hidden         |
# | "production" | on by default | on by default | off by default |
#
# To add a beta feature, add it to `BetaFeature::FEATURES`. Check whether it's enabled with
# `BetaFeature.enabled?("name", cookies)` in Ruby, `BetaFeature.enabled("name")` in Javascript, or
# `body[data-beta-features~="name"]` in CSS.
#
# Anonymous users can't access the settings page, so on testbooru and betabooru they get beta features on by default
# with no UI to turn them off, and on production they stay off.
#
# Rules for beta features:
#
# * Users control their own cookies, so anyone can turn on any feature released to their site, or turn off one that's
#   on by default. Only use beta features to choose between UI versions. Never use them to decide permissions, rate
#   limits, validations, or anything else that has to be enforced.
# * Hidden features are only hidden from the page. Their Javascript and CSS are still in the bundle on every site, so
#   don't merge anything that has to stay secret. Check `BetaFeature.enabled?("name", cookies)` in every
#   controller action a feature adds, and return a 404 if it's off.
# * Never reuse the name of a removed feature. Old cookies would turn the new feature on or off.
#
# The cookies of removed or unreleased features are deleted on the next page load (see `delete_stale_cookies`).
class BetaFeature
  # The release stages, from earliest to latest.
  STAGES = %w[testbooru betabooru production].freeze

  COOKIE_PREFIX = "beta_feature_"

  # The cookies we set, e.g. `beta_feature_new_uploader`. Other names are ignored, because we can't delete them safely:
  # Rack raises an error when it writes a cookie name with a space in it, which breaks every page.
  COOKIE_NAME_REGEX = /\A#{COOKIE_PREFIX}[a-z0-9_]+\z/

  attr_reader :name, :label, :description, :released_to

  # @return [Array<BetaFeature>] The beta features released to this site. The Beta tab is hidden when there aren't any.
  def self.all
    FEATURES.select(&:available?)
  end

  # @param cookies [Hash] The request's cookies.
  # @return [Array<BetaFeature>] The beta features that are on for this user.
  def self.enabled_features(cookies)
    all.select { |feature| feature.enabled?(cookies) }
  end

  # @param name [String] The name of the feature, e.g. "new_feature".
  # @param cookies [Hash] The request's cookies.
  # @return [Boolean] Whether the feature is released to this site and on for this user.
  def self.enabled?(name, cookies)
    find(name)&.enabled?(cookies) || false
  end

  # @param name [String] The name of the feature, e.g. "new_feature".
  # @return [BetaFeature, nil] The feature, or nil if it doesn't exist or isn't released to this site.
  def self.find(name)
    all.find { |feature| feature.name == name }
  end

  # Delete the cookies of features that were removed or aren't released to this site. Skips checking available features
  # if the user doesn't have any beta cookies, so this is cheap for everyone else.
  #
  # @param cookies [ActionDispatch::Cookies::CookieJar] The request's cookies.
  def self.delete_stale_cookies(cookies)
    beta_cookies = cookies.to_hash.keys.grep(COOKIE_NAME_REGEX)
    return if beta_cookies.empty?

    (beta_cookies - all.map(&:cookie_name)).each { |name| cookies.delete(name) }
  end

  # @return [String] This site's release stage. Unknown environments are production, so features stay hidden.
  def self.release_stage
    return "testbooru" if Rails.env.development?
    Rails.env.presence_in(STAGES) || "production"
  end

  # @param name [String] A short name for the feature, used in the cookie name, e.g. "new_feature". It's also
  #   used in HTML and Javascript, so it can only contain lowercase letters, numbers, and underscores.
  # @param label [String] The name shown in the settings, e.g. "New feature".
  # @param description [String] The description shown in the settings.
  # @param released_to [String] The latest stage the feature is available on: "testbooru", "betabooru", or "production".
  def initialize(name:, label:, description:, released_to:)
    raise ArgumentError, "invalid beta feature name: #{name.inspect}" unless name.is_a?(String) && name.match?(/\A[a-z0-9_]+\z/)
    raise ArgumentError, "invalid release stage: #{released_to.inspect}" unless released_to.in?(STAGES)

    @name = name
    @label = label
    @description = description
    @released_to = released_to
    freeze
  end

  # @return [Boolean] Whether the feature is released to this site.
  def available?
    STAGES.index(BetaFeature.release_stage) <= STAGES.index(released_to)
  end

  # @return [String] The name of the cookie that turns the feature on or off.
  def cookie_name
    "#{COOKIE_PREFIX}#{name}"
  end

  # @param cookies [Hash] The request's cookies.
  # @return [Boolean] Whether the feature is on, either because the user turned it on, or because it's on by default.
  def enabled?(cookies)
    return false unless available?

    case cookies[cookie_name]
    when "true" then true
    when "false" then false
    else BetaFeature.release_stage != "production"
    end
  end

  # Every beta feature, including ones that aren't released to this site yet.
  # Defined after `initialize` so `new` can be called here.
  FEATURES = [
    # When this is released to everyone, remove the `else` branch in TagEditorComponent.
    new(
      name: "colored_tag_input",
      label: "Colored tag input",
      description: "Color the tags in the tag box by their tag category.",
      released_to: "production",
    ),
    new(
      name: "tag_tooltips",
      label: "Tag tooltips",
      description: "Show a summary for links to tags or wiki pages.",
      released_to: "testbooru",
    ),
  ].freeze
end
