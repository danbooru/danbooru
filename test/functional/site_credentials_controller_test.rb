require "test_helper"

class SiteCredentialsControllerTest < ActionDispatch::IntegrationTest
  context "The site credentials controller" do
    setup do
      @admin = create(:admin_user)
      @member = create(:member_user)
    end

    context "new action" do
      should "be viewable by admins" do
        get_auth new_site_credential_path, @admin, reauthenticate: true

        assert_response :success
        assert_select "select[name='site_credential[site]'] option", text: "Pixiv"
      end

      should "fill in the site and fields given in the URL" do
        get_auth new_site_credential_path(site_credential: { site: "Pixiv", credential: { phpsessid: "abcd" }}), @admin, reauthenticate: true

        assert_response :success
        assert_select "select[name='site_credential[site]'] option[selected]", text: "Pixiv"
        assert_select "input[name='site_credential[credential][phpsessid]'][value='abcd']", count: 1
      end

      should "not select a site when the site in the URL is unknown" do
        get_auth new_site_credential_path(site_credential: { site: "foo" }), @admin, reauthenticate: true

        assert_response :success
        assert_select "select[name='site_credential[site]']"
        assert_select "select[name='site_credential[site]'] option[selected]", count: 0
      end

      should "not be viewable by non-admins" do
        get_auth new_site_credential_path, @member, reauthenticate: true
        assert_response 403
      end
    end

    context "create action" do
      should "return an error for a credential that isn't a string" do
        post_auth site_credentials_path, @admin, params: { site_credential: { site: "Pixiv", credential: { phpsessid: ["foo"] }}}, reauthenticate: true, as: :json
        assert_response 422
        assert_equal(["phpsessid must be a string"], response.parsed_body.dig("errors", "credential"))
      end

      should "create a new site credential" do
        post_auth site_credentials_path, @admin, params: { site_credential: { site: "Pixiv", credential: { phpsessid: " foo " }}}, reauthenticate: true
        assert_response 302

        assert_equal("Pixiv", SiteCredential.last.site)
        assert_equal("foo", SiteCredential.last.credential["phpsessid"])

        assert_equal(SiteCredential.last, ModAction.last.subject)
        assert_equal("site_credential_create", ModAction.last.category)
        assert_match(/created a site credential for/, ModAction.last.description)
        assert_equal(@admin, ModAction.last.creator)
      end

      should "not allow unrecognized credential fields" do
        post_auth site_credentials_path, @admin, params: { site_credential: { site: "Pixiv", credential: { foo: "bar" }}}, reauthenticate: true
        assert_response :success

        assert_equal(0, SiteCredential.count)
      end

      should "not allow missing credential fields" do
        post_auth site_credentials_path, @admin, params: { site_credential: { site: "Bluesky", credential: { identifier: "foo" }}}, reauthenticate: true
        assert_response :success

        assert_equal(0, SiteCredential.count)
      end

      should "return an error for an unknown or missing site" do
        post_auth site_credentials_path, @admin, params: { site_credential: { site: "foo", credential: { phpsessid: "foo" }}}, reauthenticate: true, as: :json
        assert_response 422
        assert_includes(response.parsed_body.dig("errors", "site"), "is not included in the list")

        post_auth site_credentials_path, @admin, params: { site_credential: { site: nil, credential: { phpsessid: "foo" }}}, as: :json
        assert_response 422
        assert_includes(response.parsed_body.dig("errors", "site"), "is not included in the list")

        assert_equal(0, SiteCredential.count)
      end

      should "show the form again for an unknown site" do
        post_auth site_credentials_path, @admin, params: { site_credential: { site: "Foo", credential: { foo: "bar" }}}, reauthenticate: true

        assert_response :success
        assert_select "select[name='site_credential[site]']"
        assert_equal(0, SiteCredential.count)
      end

      should "show the form again for an unknown site without a credential" do
        post_auth site_credentials_path, @admin, params: { site_credential: { site: "Foo" }}, reauthenticate: true

        assert_response :success
        assert_select "select[name='site_credential[site]']"
        assert_equal(0, SiteCredential.count)
      end

      should "keep the selected site and entered values when the form fails validation" do
        post_auth site_credentials_path, @admin, params: { site_credential: { site: "Gelbooru", credential: { user_id: "1234" }}}, reauthenticate: true
        assert_response :success

        assert_equal(0, SiteCredential.count)
        assert_select "form[x-data=?]", { site: "Gelbooru" }.to_json
        assert_select "input[name='site_credential[credential][user_id]'][value='1234']"
      end

      should "not fill in the entered values for other sites with the same fields" do
        post_auth site_credentials_path, @admin, params: { site_credential: { site: "Gelbooru", credential: { user_id: "1234" }}}, reauthenticate: true
        assert_response :success

        assert_select "input[value='1234']", count: 1
        assert_select "input[value='1234'][x-bind\\:disabled=?]", "site !== 'Gelbooru'"
      end

      should "not allow non-admins to create credentials" do
        post_auth site_credentials_path, @member, params: { site_credential: { site: "Pixiv", credential: { phpsessid: "foo" }}}, reauthenticate: true
        assert_response 403
      end
    end

    context "index action" do
      setup do
        @site_credential = create(:site_credential)
      end

      should "be viewable by admins" do
        get_auth site_credentials_path, @admin, reauthenticate: true
        assert_response :success
        assert_equal("no-store", response.headers["Cache-Control"])
      end

      should "link to the credentials of a site with a space in its name" do
        nico_seiga = create(:site_credential, site: "Nico Seiga", credential: { user_session: "foo" })
        pixiv = create(:site_credential, site: "Pixiv")

        get_auth site_credentials_path, @admin, reauthenticate: true
        assert_response :success

        get css_select("#c-site-credentials a").find { |link| link.text == "Nico Seiga" }["href"]
        assert_response :success
        assert_select "[data-id='#{nico_seiga.id}']"
        assert_select "[data-id='#{pixiv.id}']", count: 0
      end

      should "show the status of each credential" do
        create(:site_credential, is_enabled: false, status: :invalid)
        get_auth site_credentials_path, @admin, reauthenticate: true

        assert_response :success
        assert_select ".chip-green", text: "Enabled", count: 1
        assert_select ".chip-red", text: "Disabled", count: 1
        assert_select ".chip-red", text: "Invalid", count: 1
      end

      should "show whether each credential works" do
        create(:site_credential, status: :valid)
        create(:site_credential, status: :rate_limited)
        get_auth site_credentials_path, @admin, reauthenticate: true

        assert_response :success
        assert_select ".chip-green", text: "Valid", count: 1
        assert_select ".chip-red", text: "Rate limited", count: 1
        assert_select ".chip-yellow", text: "Unknown", count: 1
      end

      should "show the values, metadata, and usage of a credential" do
        travel_to(Time.zone.parse("2026-06-15 12:00:00"))
        @site_credential.update!(metadata: { "account" => { "user_name" => "bob" }}, usage_count: 1234, error_count: 56, last_used_at: 2.hours.ago, last_error_at: 3.days.ago)
        get_auth site_credentials_path, @admin, reauthenticate: true

        assert_response :success
        assert_select "td.credential-column", text: /Phpsessid\s+foo/
        assert_select "td.metadata-column", text: /User Name\s+bob/
        assert_select "td.status-column", text: /Last Used\s+about 2 hours ago\s+Last Error\s+3 days ago\s+Uses\s+1234\s+Errors\s+56/
      end

      should "not show when a credential was last used if it's unused" do
        get_auth site_credentials_path, @admin, reauthenticate: true

        assert_response :success
        assert_select "td.status-column", text: /\A\s*Uses\s+0\s+Errors\s+0\s*\z/
      end

      should "only show the delete button for credentials the user can delete" do
        personal_credential = create(:site_credential, creator: @admin, is_public: false)

        get_auth site_credentials_path, @admin, reauthenticate: true
        assert_response :success
        assert_select ".chip-blue", text: "Personal", count: 1
        assert_select "a[data-method=delete]", count: 1
        assert_select "a[data-method=delete][href='#{site_credential_path(personal_credential)}']"

        get_auth site_credentials_path, create(:superadmin_user), reauthenticate: true
        assert_response :success
        assert_select ".chip-blue", text: "Personal", count: 0
        assert_select "a[data-method=delete]", count: 1
        assert_select "a[data-method=delete][href='#{site_credential_path(@site_credential)}']"
      end

      should "show a button to enable or disable each credential" do
        disabled_credential = create(:site_credential, is_enabled: false)
        get_auth site_credentials_path, @admin, reauthenticate: true

        assert_response :success
        assert_select "a[href='#{site_credential_path(@site_credential)}'][data-params='site_credential[is_enabled]=false']", text: "Disable"
        assert_select "a[href='#{site_credential_path(disabled_credential)}'][data-params='site_credential[is_enabled]=true']", text: "Enable"
      end

      should "show the site name for credentials of sites that no longer exist" do
        @site_credential.update_columns(site: 12_345)
        get_auth site_credentials_path, @admin, reauthenticate: true

        assert_response :success
        assert_select "td.site-column", text: /unknown site #12345/
        assert_select "td.site-column a", count: 0
      end

      should "redirect to the confirm password page if the user hasn't recently authenticated" do
        login_as(@admin)
        travel_to 2.hours.from_now do
          get site_credentials_path
        end

        assert_redirected_to confirm_password_session_path(url: site_credentials_path)
      end

      should "not be viewable with an API key" do
        api_key = create(:api_key, user: @admin, permitted_ip_addresses: ["1.2.3.4"])
        ActionDispatch::Request.any_instance.stubs(:remote_ip).returns("1.2.3.4")
        get site_credentials_path(login: @admin.name, api_key: api_key.key), as: :json

        assert_redirected_to confirm_password_session_path(url: site_credentials_path(login: @admin.name, api_key: api_key.key))
      end

      should "not be viewable by non-admins" do
        get_auth site_credentials_path, @member, reauthenticate: true
        assert_response 403
      end

      should "show the user their own personal credentials" do
        personal_credential = create(:site_credential, creator: @admin, is_public: false)
        get_auth site_credentials_path, @admin, as: :json, reauthenticate: true

        assert_response :success
        assert_equal([personal_credential.id, @site_credential.id], response.parsed_body.pluck("id"))
      end

      should "not show personal credentials belonging to other admins" do
        @personal_credential = create(:site_credential, creator: create(:admin_user), is_public: false, credential: { phpsessid: "secret" })
        get_auth site_credentials_path, @admin, as: :json, reauthenticate: true

        assert_response :success
        assert_equal([@site_credential.id], response.parsed_body.pluck("id"))
      end
    end

    context "show action" do
      should "be viewable by admins" do
        @site_credential = create(:site_credential)
        get_auth site_credential_path(@site_credential), @admin, reauthenticate: true

        assert_redirected_to site_credentials_path(search: { id: @site_credential.id })
      end

      should "redirect to the confirm password page if the user hasn't recently authenticated" do
        @site_credential = create(:site_credential)
        login_as(@admin)
        travel_to 2.hours.from_now do
          get site_credential_path(@site_credential, format: :json)
        end

        assert_redirected_to confirm_password_session_path(url: site_credential_path(@site_credential, format: :json))
      end

      should "not be viewable by non-admins" do
        @site_credential = create(:site_credential)
        get_auth site_credential_path(@site_credential), @member, reauthenticate: true

        assert_response 403
      end

      should "show the user their own personal credential" do
        @site_credential = create(:site_credential, creator: @admin, is_public: false)
        get_auth site_credential_path(@site_credential), @admin, as: :json, reauthenticate: true

        assert_response :success
        assert_equal(@site_credential.id, response.parsed_body["id"])
      end

      should "not show personal credentials belonging to other admins" do
        @site_credential = create(:site_credential, creator: create(:admin_user), is_public: false)
        get_auth site_credential_path(@site_credential), @admin, as: :json, reauthenticate: true

        assert_response 403
      end
    end

    context "update action" do
      should "allow admins to disable credentials" do
        @site_credential = create(:site_credential)
        put_auth site_credential_path(@site_credential), @admin, params: { site_credential: { is_enabled: false }}, reauthenticate: true

        assert_redirected_to site_credentials_path
        assert_equal(false, @site_credential.reload.is_enabled?)

        assert_equal(@site_credential, ModAction.last.subject)
        assert_equal("site_credential_disable", ModAction.last.category)
        assert_match(/disabled a site credential for/, ModAction.last.description)
        assert_equal(@admin, ModAction.last.creator)
      end

      should "allow admins to enable credentials" do
        @site_credential = create(:site_credential, is_enabled: false)
        put_auth site_credential_path(@site_credential), @admin, params: { site_credential: { is_enabled: true }}, reauthenticate: true

        assert_redirected_to site_credentials_path
        assert_equal(true, @site_credential.reload.is_enabled?)

        assert_equal(@site_credential, ModAction.last.subject)
        assert_equal("site_credential_enable", ModAction.last.category)
        assert_match(/enabled a site credential for/, ModAction.last.description)
        assert_equal(@admin, ModAction.last.creator)
      end

      should "not allow admins to modify credentials" do
        @site_credential = create(:site_credential, credential: { phpsessid: "old" })
        put_auth site_credential_path(@site_credential), @admin, params: { site_credential: { credential: { phpsessid: "new" }}}, reauthenticate: true

        assert_response 403
        assert_equal({ phpsessid: "old" }, @site_credential.reload.credential.symbolize_keys)
      end

      should "allow admins to disable credentials for sites that no longer exist" do
        @site_credential = create(:site_credential)
        @site_credential.update_columns(site: 12_345)
        put_auth site_credential_path(@site_credential), @admin, params: { site_credential: { is_enabled: false }, format: :js }, xhr: true, reauthenticate: true

        assert_response :success
        assert_equal(false, @site_credential.reload.is_enabled?)
        assert_equal("disabled a site credential for unknown site #12345", ModAction.last.description)
      end

      should "not allow non-admins to update credentials" do
        @site_credential = create(:site_credential)
        put_auth site_credential_path(@site_credential), @member, params: { site_credential: { is_enabled: false }}, reauthenticate: true

        assert_response 403
        assert_equal(true, @site_credential.reload.is_enabled?)
      end

      should "not allow admins to update personal credentials belonging to other admins" do
        @site_credential = create(:site_credential, creator: create(:admin_user), is_public: false)
        put_auth site_credential_path(@site_credential), @admin, params: { site_credential: { is_enabled: false }}, reauthenticate: true

        assert_response 403
        assert_equal(true, @site_credential.reload.is_enabled?)
      end
    end

    context "destroy action" do
      should "allow a superadmin to delete credentials" do
        @user = create(:superadmin_user)
        @site_credential = create(:site_credential)
        assert_equal(true, ModAction.exists?(category: "site_credential_create"))

        delete_auth site_credential_path(@site_credential), @user, reauthenticate: true

        assert_redirected_to site_credentials_path
        assert_equal(0, SiteCredential.count)

        assert_nil(ModAction.last.subject)
        assert_equal("site_credential_delete", ModAction.last.category)
        assert_match(/deleted a site credential for/, ModAction.last.description)
        assert_equal(@user, ModAction.last.creator)
        assert_equal(false, ModAction.exists?(category: "site_credential_create"))
      end

      should "allow a superadmin to delete credentials for sites that no longer exist" do
        @site_credential = create(:site_credential)
        @site_credential.update_columns(site: 12_345)
        delete_auth site_credential_path(@site_credential), create(:superadmin_user), params: { format: :js }, xhr: true, reauthenticate: true

        assert_response :success
        assert_equal(0, SiteCredential.count)
        assert_equal("deleted a site credential for unknown site #12345", ModAction.last.description)
      end

      should "not allow non-owners to delete credentials" do
        @site_credential = create(:site_credential)
        delete_auth site_credential_path(@site_credential), @admin, reauthenticate: true

        assert_response 403
        assert_equal(1, SiteCredential.count)
      end

      should "not allow a superadmin to delete personal credentials belonging to other admins" do
        @site_credential = create(:site_credential, creator: create(:admin_user), is_public: false)
        delete_auth site_credential_path(@site_credential), create(:superadmin_user), reauthenticate: true

        assert_response 403
        assert_equal(1, SiteCredential.count)
      end
    end
  end
end
