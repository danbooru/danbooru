# frozen_string_literal: true

# Allow Rails URL helpers to be used outside of views.
#
# @example
#   Routes.posts_path(tags: "touhou")
#   => "/posts?tags=touhou"
#
# @see config/routes.rb
# @see https://guides.rubyonrails.org/routing.html
class Routes
  include Singleton
  # Inline RBS can't parse `include` of a method call, but skips it with an explicit receiver (see sig/routes.rbs).
  self.include Rails.application.routes.url_helpers # rubocop:disable Style/RedundantSelf

  # The scheme, host, and port to use in full URLs (e.g. `Routes.post_url(post)`).
  def default_url_options #: Hash[untyped, untyped]
    Rails.application.config.action_mailer.default_url_options
  end

  class << self
    delegate_missing_to :instance
  end
end
