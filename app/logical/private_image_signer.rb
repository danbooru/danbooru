# frozen_string_literal: true

# Signs the URLs of private images, like the images of banned posts, so that Cloudflare can check that a URL was made for
# someone who can see the image.
#
# The `uid` param is the user the URL was made for, so a shared link can be traced back to them. The `key` param is the
# time the URL expires, and an HMAC of the user ID, the image's md5, and the expiry time:
#
#     ?uid=1234&key=1766404800-5d41402abc4b2a76b9719d911017c5925d41402abc4b2a76b9719d911017c592
class PrivateImageSigner
  EXPIRY = 30.minutes

  # Round the expiry time up, so URLs don't change on every page load and browsers can cache the images.
  EXPIRY_ROUNDING = 5.minutes

  attr_reader :secret

  # @rbs secret: String?
  def initialize(secret: Danbooru.config.private_image_key)
    @secret = secret
  end

  def enabled? #: bool
    secret.present?
  end

  # @rbs md5: String -- The md5 of the original file. All sizes of an image have the same signature.
  # @rbs user: User -- The user the URL is for.
  # @rbs return: Hash[Symbol, untyped] -- The params to add to the image URL.
  def params(md5, user)
    expires_at = EXPIRY.from_now.to_i.ceildiv(EXPIRY_ROUNDING.to_i) * EXPIRY_ROUNDING.to_i
    signature = OpenSSL::HMAC.hexdigest("SHA256", secret, "#{user.id}/#{md5}/#{expires_at}")

    { uid: user.id, key: "#{expires_at}-#{signature}" }
  end
end
