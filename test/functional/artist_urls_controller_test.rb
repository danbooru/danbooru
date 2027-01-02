require "test_helper"

class ArtistURLsControllerTest < ActionDispatch::IntegrationTest
  context "The artist urls controller" do
    setup do
      @artist = create(:artist, name: "bkub", url_string: "-http://bkub.com")
      @banned = create(:artist, name: "danbo", is_banned: true, url_string: "https://danbooru.donmai.us")
    end

    context "index page" do
      should "list the URLs" do
        get artist_urls_path

        assert_response :success
        assert_select "#artist-url-#{@artist.urls.first.id}", text: /bkub/
        assert_select "#artist-url-#{@artist.urls.first.id} a[href='http://bkub.com']"
      end

      should "ignore orders with Unicode characters" do
        get artist_urls_path(search: { order: "iſ_active" })
        assert_response :success
      end

      should "use the default order for an order that's an array or hash" do
        get artist_urls_path(search: { order: ["url"] }), as: :json
        assert_response :success
        assert_equal((@banned.urls + @artist.urls).map(&:id), response.parsed_body.pluck("id"))

        get artist_urls_path(search: { order: { x: "url" }}), as: :json
        assert_response :success
        assert_equal((@banned.urls + @artist.urls).map(&:id), response.parsed_body.pluck("id"))
      end

      should "order URLs with the same update time by ID" do
        urls = [@artist, @banned, create(:artist, url_string: "https://example.com")].map { |artist| artist.urls.first }
        urls.values_at(1, 0, 2).each { |url| url.update!(updated_at: Time.utc(2026, 1, 1)) }

        get artist_urls_path(search: { order: "updated_at_asc" }), as: :json
        assert_equal(urls.map(&:id), response.parsed_body.pluck("id"))

        get artist_urls_path(search: { order: "updated_at_desc" }), as: :json
        assert_equal(urls.map(&:id).reverse, response.parsed_body.pluck("id"))
      end

      should "find URLs by an artist name with a space" do
        artist = create(:artist, name: "ver_artist", url_string: "https://twitter.com/barbar")
        get artist_urls_path(search: { artist: { name: "Ver Artist" }}), as: :json

        assert_response :success
        assert_equal([artist.urls.sole.id], response.parsed_body.pluck("id"))
      end

      should respond_to_search.with { @banned.urls + @artist.urls }
      should respond_to_search(url_matches: "*bkub*").with { @artist.urls }
      should respond_to_search(is_active: "false").with { @artist.urls }
      should respond_to_search(order: "id_asc").with { @artist.urls + @banned.urls }
      should respond_to_search(order: "url_asc").with { @artist.urls + @banned.urls }

      should respond_to_search(artist: { name: "bkub" }).with { @artist.urls }
      should respond_to_search(artist: { is_banned: "true" }).with { @banned.urls }

      should "return 422 for an artist search param that isn't a hash" do
        get artist_urls_path(search: { artist: "foo" })
        assert_response 422
      end

      should "keep the artist's name in the search form" do
        create(:artist, name: "foo", url_string: "https://foo.example.com")

        get artist_urls_path(search: { artist: { name: "foo" }})

        assert_response :success
        assert_select "input[name='search[artist][name]'][value=foo]"
        assert_select "tbody tr", 1
      end
    end
  end
end
