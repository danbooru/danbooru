require "test_helper"

class SourceSiteTest < ActiveSupport::TestCase
  context "Source::Site" do
    should "find a site" do
      pixiv = Source::Site.find("Pixiv")

      assert_equal("Pixiv", pixiv.name)
      assert_equal("pixiv", pixiv.internal_name)
      assert_equal(11_197_707, pixiv.site_id)
      assert_equal("https://www.pixiv.net", pixiv.url.to_s)
      assert_includes(pixiv.domains, "pixiv.net")
      assert_includes(pixiv.domains, "pximg.net")
      assert_equal(Source::URL::Pixiv, pixiv.url_class)
      assert_includes(Source::Site.find_by_domain("pixiv.net"), pixiv)
    end

    should "have unique IDs for all sites" do
      sites = Source::Site.sites
      assert_equal(sites.size, sites.map(&:site_id).uniq.size)
    end

    should "set option properties in a block" do
      site = Source::Site.new(name: "Example")
      option = site.option(:foo) do
        type :boolean
        default true
        help "Foo"
      end
      credential = site.credential(:bar) { type :integer }

      assert_equal(:boolean, option.type)
      assert_equal(true, option.default)
      assert_equal("Foo", option.help)
      assert_equal(:integer, credential.type)
      assert_equal(:credential, credential.kind)
      assert_equal(:baz, Source::Site::OptionDefinition.new(site, :foo) { name "baz" }.name)
      assert_equal([credential], site.credentials)
    end

    should "set an option's name in a block" do
      site = Source::Site.new(name: "Example")
      site.option { name :foo }
      site.option(:bar) { name :baz }

      assert_equal(%w[foo baz], site.options.keys)
      assert_equal(:foo, site.options[:foo].name)
    end
  end
end
