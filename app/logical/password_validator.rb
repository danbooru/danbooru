# frozen_string_literal: true

# Validates that a password hasn't appeared in a data breach on another site. Used to stop users from choosing passwords
# that attackers will try first, and to verify logins with existing passwords that were leaked.
#
# @example
#   validates :password, password: true
#
# @see https://haveibeenpwned.com/API/v3#PwnedPasswords
# @see https://guides.rubyonrails.org/active_record_validations.html#custom-validators
class PasswordValidator < ActiveModel::EachValidator
  def validate_each(user, attribute, password)
    if user.errors.none? && self.class.breached?(password)
      user.errors.add(attribute, "has appeared in a data breach on another site. Choose a password you haven't used anywhere else")
    end
  end

  # Check the password against the Pwned Passwords API. Only the first 5 characters of the password's SHA-1 hash are
  # sent. The API returns the remaining hash characters of every breached password with that prefix, in the format
  # "<35-character hash suffix>:<count>", one per line. Padding entries have a count of 0.
  #
  # @rbs password: String? -- The password to check.
  # @rbs return: bool -- True if the password has appeared in a breach. False if it hasn't, if the check is disabled, or
  #   if the API failed or timed out.
  def self.breached?(password)
    return false unless Danbooru.config.pwned_passwords_enabled?.to_s.truthy?

    sha1 = Digest::SHA1.hexdigest(password.to_s).upcase
    prefix, suffix = sha1.first(5), sha1.from(5)

    # Cached because signing up and logging in can check the password more than once. Failures are cached too, so
    # that they only wait for one timeout.
    http = Danbooru::Http.external.timeout(2).cache(1.minute, if: ->(response) { response.status != 429 })
    response = http.headers("Add-Padding": "true").get("https://api.pwnedpasswords.com/range/#{prefix}")
    if response.status != 200
      DanbooruLogger.info("Pwned Passwords API request failed (HTTP #{response.status})", status: response.status.to_i)
      return false
    end

    response.to_s.each_line.any? do |line|
      hash_suffix, count = line.strip.split(":", 2)
      hash_suffix == suffix && count.to_i > 0
    end
  end
end
