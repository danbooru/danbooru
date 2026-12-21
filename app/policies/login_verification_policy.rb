# frozen_string_literal: true

class LoginVerificationPolicy < ApplicationPolicy
  # The signed link from the email is the only credential, so anyone with it can verify the login, including users
  # who are logged in on another device.
  def create?
    true
  end

  # Only verifying is limited, not opening the link, because email scanners that open links would use up the limit for
  # everyone on their network.
  def rate_limit_for_create(**_options)
    { rate: 1.0 / 1.minute, burst: 10 }
  end
end
