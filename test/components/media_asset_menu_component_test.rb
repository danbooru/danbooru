require "test_helper"

class MediaAssetMenuComponentTest < ViewComponent::TestCase
  context "The MediaAssetMenuComponent" do
    should "render the download, copy ID, and reverse image search links" do
      media_asset = create(:media_asset)
      file_url = media_asset.original.file_url

      render_inline(MediaAssetMenuComponent.new(media_asset: media_asset, current_user: User.anonymous))

      assert_css(".popup-menu[data-hide-on-click=false]")
      assert_css("li[data-hide-on-click=true] a[href='#{file_url}?download=1'][download='#{media_asset.original.file_name}']", text: "Download")
      assert_css("li[data-hide-on-click=true] a.media-asset-copy-id", text: "Copy ID")
      assert_css("a[href='https://saucenao.com/search.php?url=#{CGI.escape(file_url)}']", text: "SauceNAO")
      assert_css("a[href='https://ascii2d.net/search/url/#{CGI.escape(file_url)}']", text: "Ascii2D")
      assert_css("a[href='https://onegai.moe/search?url=#{CGI.escape(file_url)}']", text: "onegai.moe")
      assert_css("a[href='https://yandex.com/images/search?rpt=imageview&url=#{CGI.escape(file_url)}']", text: "Yandex")
      assert_css("a[href='https://lens.google.com/uploadbyurl?url=#{CGI.escape(file_url)}']", text: "Google")
      assert_css("a[href='https://www.bing.com/images/searchbyimage?cbir=sbi&imgurl=#{CGI.escape(file_url)}']", text: "Bing")
      assert_css("a[href='/iqdb_queries?search%5Bmedia_asset_id%5D=#{media_asset.id}']", text: Danbooru.config.app_name)
    end
  end
end
