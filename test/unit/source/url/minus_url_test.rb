require "test_helper"

module Source::Tests::URL
  class MinusUrlTest < ActiveSupport::TestCase
    context "Minus URLs" do
      should parse_url("http://i1.minus.com/ibb0DuE2Ds0yE6.jpg").into(
        page_url: "http://minus.com/i/bb0DuE2Ds0yE6",
      )

      should parse_url("http://minus.com/pages/about").into(page_url: nil, profile_url: nil, bad_source?: true)
    end

    should parse_url("http://i1.minus.com/ibb0DuE2Ds0yE6.jpg").into(site_name: "Minus")
  end
end
