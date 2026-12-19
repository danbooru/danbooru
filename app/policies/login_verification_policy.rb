# frozen_string_literal: true

class LoginVerificationPolicy < ApplicationPolicy
  # The signed link from the email is the only credential, so anyone with it can verify the login, including users
  # who are logged in on another device.
  def create?
    true
  end

  # Opening the link checks the token too, so it gets the same limit as verifying it.
  def rate_limit_for_new(**_options)
    { rate: 1.0 / 1.minute, burst: 10 }
  end

  def rate_limit_for_create(**_options)
    { rate: 1.0 / 1.minute, burst: 10 }
  end
end
