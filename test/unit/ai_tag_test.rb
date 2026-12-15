require "test_helper"

class AITagTest < ActiveSupport::TestCase
  context "during validation" do
    subject { build(:ai_tag) }

    should validate_inclusion_of(:score).in_range(0..100)
  end
end
