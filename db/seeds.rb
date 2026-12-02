require "securerandom"

# The system account's name is reserved, so skip the name validation that runs on `:create`.
unless User.exists?(name: Danbooru.config.system_user)
  User.new(
    name: Danbooru.config.system_user,
    password: SecureRandom.base64(32),
    level: User::Levels::MODERATOR,
  ).save!(context: :system_user)
end
