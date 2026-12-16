require "test_helper"

class ForumTopicVisitTest < ActiveSupport::TestCase
  context "during validation" do
    subject { build(:forum_topic_visit) }

    should define_enum_for(:status).with_default(:normal)
    should allow_value("unread").for(:status)
    should_not allow_value("bogus").for(:status)
  end
end
