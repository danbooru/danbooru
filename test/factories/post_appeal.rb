FactoryBot.define do
  factory :post_appeal do
    creator
    post { association :deleted_post }
    reason { "xxx" }
  end
end
