FactoryBot.define do
  factory :post_disapproval do
    user factory: :approver_user
    post factory: :pending_post
    reason { PostDisapproval::REASONS.sample }
    message { Faker::Lorem.sentence }
  end
end
