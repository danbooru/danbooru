# frozen_string_literal: true

# A DMCA takedown request submitted through the form at /dmca. Only visible to superadmins.
#
# The personal info is encrypted in the database, and is purged once the request has been handled or rejected
# and is older than PERSONAL_INFO_RETENTION.
class DmcaRequest < ApplicationRecord
  PERSONAL_INFO_RETENTION = 90.days
  MAX_LINKIFIED_URLS = 500

  attr_accessor :updater, :ban_posts

  # Reserved for future claimant-facing status lookup URLs (unused for now).
  attribute :public_id, :string, default: -> { SecureRandom.alphanumeric(16, chars: [*"0".."9", *"a".."z"]) }

  encrypts :submitter_name, :submitter_email, deterministic: true
  encrypts :address, :proof, :signature

  # Hide personal info in `inspect` and exception messages.
  self.filter_attributes += %i[submitter_name submitter_email address proof signature]

  has_many :mod_actions, as: :subject, dependent: :destroy

  normalizes :submitter_name, :signature, with: ->(value) { value.unicode_normalize(:nfc).strip }
  normalizes :submitter_email, with: ->(value) { value.unicode_normalize(:nfc).strip.downcase }
  # Browsers submit line breaks in textareas as CRLF. URLs aren't Unicode normalized because that would change them.
  normalizes :address, :proof, with: ->(value) { value.unicode_normalize(:nfc).gsub("\r\n", "\n").strip }
  normalizes :infringing_urls, :original_urls, with: ->(value) { value.gsub("\r\n", "\n").strip }

  # The request's contents can't be changed after it's submitted, so they're only validated on create.
  with_options on: :create do
    validates :submitter_name, :signature, visible_string: true, length: { maximum: 200 }
    validates :submitter_email, presence: true, length: { maximum: 200 }
    validate { errors.add(:submitter_email, "is invalid") if submitter_email.present? && !Danbooru::EmailAddress.is_valid?(submitter_email) }
    validates :address, length: { maximum: 1000 }
    validates :proof, length: { maximum: 10_000 }
    validates :infringing_urls, :original_urls, visible_string: true, length: { maximum: 50_000 }
  end

  enum :status, {
    pending: 0,
    rejected: 1,
    handled: 2,
  }, validate: true

  with_options on: :update, if: :status_changed? do
    validates :status, exclusion: { in: %w[pending], message: "can't be set back to pending" }
    validates :updater, presence: true
  end

  with_options on: :update, if: :ban_posts do
    validates :updater, presence: true
    validate :validate_ban_posts
  end

  before_create :parse_danbooru_urls
  after_update :create_modaction
  after_update_commit :queue_ban_posts_job, if: :ban_posts

  # Save the infringing URLs that point to this site, and the IDs of the existing posts they point to. URLs count as
  # this site's if they're on the canonical domain, an alternate domain, or the domain images are served from.
  #
  # https://danbooru.donmai.us/posts/1234 => 1234
  # https://danbooru.donmai.us/media_assets/5678 => the post with media asset 5678
  # https://cdn.donmai.us/original/8d/81/8d819da4871c3ca39f428999df8220ce.jpg => the post with MD5 8d819da4871c3ca39f428999df8220ce
  def parse_danbooru_urls
    site_hosts = [Danbooru.config.canonical_url, Danbooru.config.storage_manager.base_url].filter_map { |url| Danbooru::URL.parse(url)&.host }
    site_hosts = (site_hosts + Danbooru.config.alternate_domains).map(&:downcase)

    urls = infringing_urls.scan(Danbooru::URL::TEXT_URL_REGEX).uniq
    urls = urls.select { |url| site_hosts.any? { |host| url.downcase.include?(host) } }
    urls = urls.filter_map { |url| Danbooru::URL.parse(url) }.select { |url| url.host.downcase.in?(site_hosts) }
    urls = urls.map { |url| Source::URL::Danbooru2.new(url) } # Parse the URL as a Danbooru URL, even if the site isn't on donmai.us.
    self.danbooru_urls = urls.map(&:original_url)

    post_ids = urls.filter_map(&:post_id).uniq
    media_asset_ids = urls.filter_map(&:media_asset_id).uniq

    # Look up the media assets first, because a subquery inside an OR makes Postgres scan the whole posts table.
    md5s = urls.filter_map { |url| url.md5&.downcase } + MediaAsset.where(id: media_asset_ids).pluck(:md5)

    self.post_ids = Post.where(id: post_ids).or(Post.where(md5: md5s.uniq)).order(:id).pluck(:id)
  end

  def posts
    Post.where(id: post_ids)
  end

  # @return [ActiveRecord::Relation<Post>] The request's posts that aren't banned yet.
  def unbanned_posts
    posts.where(is_banned: false)
  end

  def self.prune!
    where.not(status: :pending).where(created_at: ...PERSONAL_INFO_RETENTION.ago).where.not(submitter_name: nil).update_all(submitter_name: nil, submitter_email: nil, address: nil, proof: nil, signature: nil, updated_at: Time.zone.now) # rubocop:disable Rails/SkipsModelValidations
  end

  def self.search(params, current_user)
    q = search_attributes(params, current_user: current_user)

    parsed = parse_search_params!(params, infringing_url: :string)
    if parsed[:infringing_url]
      url = parsed[:infringing_url]
      pattern = url.include?("*") ? url : "*#{url.escape_wildcards}*"
      q = q.where_ilike(:infringing_urls, pattern)
    end

    q.apply_default_order(params)
  end

  def purged?
    submitter_name.nil?
  end

  def create_modaction
    return unless saved_change_to_status?

    ModAction.log(%{#{status} "DMCA request ##{id}":#{Routes.dmca_request_path(self)}}, :"dmca_request_#{status}", subject: self, user: updater)
  end

  def queue_ban_posts_job
    BanDmcaRequestPostsJob.perform_later(self, updater)
  end

  def validate_ban_posts
    errors.add(:base, "Posts can't be banned from a rejected DMCA request") if rejected?
  end
end
