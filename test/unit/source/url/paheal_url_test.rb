require "test_helper"

module Source::Tests::URL
  class PahealUrlTest < ActiveSupport::TestCase
    context "Paheal URLs" do
      should parse_url("http://rule34-data-010.paheal.net/_images/854806addcd3b1246424e7cea49afe31/852405%20-%20Darkstalkers%20Felicia.jpg").into(
        page_url: "https://rule34.paheal.net/post/view/852405",
      )
    end

    should parse_url("http://rule34-data-010.paheal.net/_images/854806addcd3b1246424e7cea49afe31/852405%20-%20Darkstalkers%20Felicia.jpg").into(site_name: "Paheal")

    should parse_url("https://rule34.paheal.net/post/view/852405").into(page_url: "https://rule34.paheal.net/post/view/852405", bad_source?: false)
    should parse_url("http://rule34.paheal.net/post/view/852405?search=Felicia#c1").into(page_url: "https://rule34.paheal.net/post/view/852405")
    should parse_url("https://rule34.paheal.net/post/view/abc").into(page_url: nil)
    should parse_url("https://rule34.paheal.net/post/view").into(page_url: nil)
    should parse_url("https://rule34.paheal.net/post/view/852405%FF").into(page_url: nil)
    should parse_url("https://RULE34.PAHEAL.NET/post/view/852405").into(page_url: "https://rule34.paheal.net/post/view/852405")
    should parse_url("https://rule34.paheal.net/post/list/Reach025/1").into(page_url: nil, bad_source?: true)
  end
end
