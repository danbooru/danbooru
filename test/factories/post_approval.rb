FactoryBot.define do
  factory :post_approval do
    user factory: :moderator_user
    post factory: :pending_post
  end
end
