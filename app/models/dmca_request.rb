# frozen_string_literal: true

# A DMCA takedown request submitted through the form at /dmca. Only visible to superadmins.
#
# The personal info is encrypted in the database, and is redacted once the request has been handled or rejected
# and is older than PERSONAL_INFO_RETENTION.
class DmcaRequest < ApplicationRecord
  PERSONAL_INFO_RETENTION = 90.days
  MAX_LINKIFIED_URLS = 500

  # Hide personal info in `inspect` and exception messages.
  self.filter_attributes += %i[submitter_name submitter_email address proof signature]

  attr_accessor :updater, :request

  attribute :id, :id, limit: 8
  attribute :submitter_email, :email_address

  # Reserved for future claimant-facing status lookup URLs (unused for now).
  attribute :public_id, :string, default: -> { SecureRandom.alphanumeric(16, chars: [*"0".."9", *"a".."z"]) }

  enum :status, {
    pending: 0,
    rejected: 1,
    handled: 2,
  }, validate: true

  encrypts :submitter_name, :submitter_email, deterministic: true
  encrypts :address, :proof, :signature

  has_many :mod_actions, as: :subject, dependent: :destroy

  normalizes :submitter_name, :signature, with: ->(value) { value.unicode_normalize(:nfc).strip }
  normalizes :submitter_email, with: ->(email) { Danbooru::EmailAddress.new(email.to_s.downcase) }
  # Browsers submit line breaks in textareas as CRLF. URLs aren't Unicode normalized because that would change them.
  normalizes :address, :proof, with: ->(value) { value.unicode_normalize(:nfc).gsub("\r\n", "\n").strip }
  normalizes :infringing_urls, :original_urls, with: ->(value) { value.gsub("\r\n", "\n").strip }

  validates :submitter_name, :signature, visible_string: true, length: { maximum: 200 }, on: :create
  validates :address, length: { maximum: 1000 }
  validates :proof, length: { maximum: 10_000 }
  validates :infringing_urls, visible_string: true, length: { maximum: 50_000 }
  validates :original_urls, visible_string: true, length: { maximum: 50_000 }
  validates :post_ids, array: { numericality: { only_integer: true, message: "must only contain post IDs" }}, existing_posts: true, if: :post_ids_changed?
  validates :status, exclusion: { in: %w[pending], message: "can't be set back to pending" }, if: :status_changed?
  validates :updater, presence: true, on: :update, if: :status_changed?
  validate :validate_submitter_email, on: :create
  validates :perjury_agree, :good_faith_agree, acceptance: { allow_nil: false }, on: :create
  validate :validate_captcha, if: :request

  before_create :parse_danbooru_urls
  after_update :create_modaction, if: :saved_change_to_status?
  after_create_commit :send_emails

  scope :resolved, -> { where.not(status: :pending) }
  scope :redacted, -> { where(submitter_name: nil) }
  scope :unredacted, -> { where.not(submitter_name: nil) }
  scope :past_retention, -> { where(created_at: ...PERSONAL_INFO_RETENTION.ago) }
  scope :redactable, -> { resolved.unredacted.past_retention }

  def self.prune!
    redactable.update_all(submitter_name: nil, submitter_email: nil, address: nil, proof: nil, signature: nil, updated_at: Time.zone.now) # rubocop:disable Rails/SkipsModelValidations
  end

  def self.search(params, current_user)
    q = search_attributes(params, current_user: current_user)

    q.apply_default_order(params)
  end

  def posts
    Post.where(id: post_ids)
  end

  # The request's posts that aren't banned yet.
  def unbanned_posts #: Post::ActiveRecord_Relation
    posts.where(is_banned: false)
  end

  # @rbs user: User
  def ban_posts(user)
    if rejected?
      errors.add(:base, "Posts can't be banned from a rejected DMCA request")
    else
      BanDmcaRequestPostsJob.perform_later(self, user)
    end
  end

  def redacted?
    submitter_name.nil?
  end

  private

  def validate_submitter_email
    # Invalid addresses are cast to nil, so check the address as it was given to tell them apart from blank ones.
    if submitter_email_before_type_cast.blank?
      errors.add(:submitter_email, "can't be blank")
    elsif submitter_email.nil?
      errors.add(:submitter_email, "is invalid")
    end
  end

  def validate_captcha
    # A captcha can only be verified once, so memoize the result for when the request is validated again on save.
    @captcha_solved = CaptchaService.new.verify_request(request) if @captcha_solved.nil?
    errors.add(:base, "The captcha wasn't completed. Please try again") unless @captcha_solved
  end

  # Save the infringing URLs that point to this site, and the IDs of the existing posts they point to.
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

  def create_modaction
    ModAction.log(%{#{status} "DMCA request ##{id}":#{Routes.dmca_request_path(self)}}, :"dmca_request_#{status}", subject: self, user: updater)
  end

  def send_emails
    # This limit stops someone from using many IPs to spam the same email address, without blocking the legitimate
    # account holder from submitting a request.
    UserMailer.with_request(request, dmca: self).dmca_confirmation.deliver_later unless confirmation_email_limited?
    UserMailer.with_request(request, dmca: self).dmca_complaint.deliver_later
  end

  def confirmation_email_limited?
    canonical_email = submitter_email.canonicalized_address.to_s
    RateLimiter.new("dmca_requests:email", ["email/#{Digest::SHA256.hexdigest(canonical_email)}"], rate: 1.0 / 15.minutes, burst: 3).limited?
  end
end
