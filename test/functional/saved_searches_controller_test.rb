require "test_helper"

class SavedSearchesControllerTest < ActionDispatch::IntegrationTest
  context "The saved searches controller" do
    setup do
      @user = create(:user)
      @saved_search = create(:saved_search, user: @user)
      SavedSearch.stubs(:redis).returns(MockRedis.new)
    end

    should "return 404 for actions that don't exist" do
      get_auth "/saved_searches/#{@saved_search.id}", @user
      assert_response 404
    end

    context "new action" do
      should "render for html and js" do
        get_auth new_saved_search_path(saved_search: { query: "touhou" }), @user
        assert_response :success

        get_auth new_saved_search_path(saved_search: { query: "touhou" }), @user, xhr: true, as: :js
        assert_response :success
        assert_includes response.body, "Danbooru.Dialog.open("
      end

      should "not allow anonymous users" do
        get new_saved_search_path
        assert_response 403
      end
    end

    context "edit action" do
      should "render for html and js" do
        get_auth edit_saved_search_path(@saved_search), @user

        assert_response :success
        assert_select "input[name='saved_search[query]'][value='#{@saved_search.query}']"

        get_auth edit_saved_search_path(@saved_search), @user, xhr: true, as: :js
        assert_response :success
        assert_includes response.body, "Danbooru.Dialog.open("
      end

      should "not allow editing another user's saved search" do
        get_auth edit_saved_search_path(@saved_search), create(:user)
        assert_response 403
      end
    end

    context "index action" do
      should "render" do
        get_auth saved_searches_path, @user
        assert_response :success
        assert_select "#saved-search-#{@saved_search.id}"
      end

      should "render when Redis is down" do
        SavedSearch.stubs(:redis).returns(Redis.new(url: "redis://127.0.0.1:1"))
        get_auth saved_searches_path, @user

        assert_response :success
        assert_select "#saved-search-#{@saved_search.id}"
      end

      context "with several saved searches" do
        setup do
          @saved_search.update!(query: "touhou", labels: ["a"])
          @other_search = create(:saved_search, user: @user, query: "vocaloid", labels: ["b"])
        end

        searches = respond_to_search.as_user { @user }
        should searches.search_params(label: "b").with { @other_search }
        should searches.search_params(order: "query").with { [@saved_search, @other_search] }
        should searches.search_params(order: "label").with { [@saved_search, @other_search] }
      end

      should "not show another user's saved searches" do
        get_auth saved_searches_path, create(:user)

        assert_response :success
        assert_select "#saved-search-#{@saved_search.id}", count: 0
      end

      should "not show another user's saved searches in the API" do
        get_auth saved_searches_path, create(:user), as: :json

        assert_response :success
        assert_equal([], response.parsed_body)
      end

      should "not allow anonymous users" do
        get saved_searches_path
        assert_response 403
      end
    end

    context "create action" do
      should "return an error for a missing query" do
        assert_no_difference("SavedSearch.count") do
          post_auth saved_searches_path, @user, params: { saved_search: { label_string: "artist" }}, as: :json
        end

        assert_response 422
      end

      should "not allow anonymous users to save searches" do
        assert_no_difference("SavedSearch.count") do
          post saved_searches_path, params: { saved_search: { query: "bkub" }}, as: :json
        end

        assert_response 403
      end

      should "create a saved search for the user" do
        post_auth saved_searches_path, @user, params: { saved_search: { query: "bkub", label_string: "artist" }}

        saved_search = SavedSearch.last
        assert_redirected_to saved_search
        assert_equal(@user, saved_search.user)
        assert_equal("bkub", saved_search.query)
        assert_equal(["artist"], saved_search.labels)
      end

      should "not allow saving a search the user has already saved" do
        @saved_search = create(:saved_search, user: @user, query: "bkub", label_string: "artist")

        assert_no_difference("SavedSearch.count") do
          post_auth saved_searches_path, @user, params: { saved_search: { query: " BKUB ", label_string: "favorite" }}, as: :json
        end

        assert_response 422
        assert_equal(["has already been saved"], response.parsed_body.dig("errors", "query"))
        assert_equal(%w[artist], @saved_search.reload.labels)
      end

      should "show an error in the notice when saving a search the user has already saved" do
        create(:saved_search, user: @user, query: "bkub")

        assert_no_difference("SavedSearch.count") do
          post_auth saved_searches_path(format: :js), @user, params: { saved_search: { query: "bkub" }}
        end

        assert_match(/Query has already been saved/, response.body)
      end

      should "return 422 for a duplicate search saved at the same time as another one" do
        create(:saved_search, user: @user, query: "bkub")
        SavedSearch.any_instance.stubs(:valid?).returns(true)

        assert_no_difference("SavedSearch.count") do
          post_auth saved_searches_path, @user, params: { saved_search: { query: "bkub" }}, as: :json
        end

        assert_response 422
        assert_equal("That record already exists.", response.parsed_body["message"])
      end

      should "return an error for a query that's too long" do
        assert_no_difference("SavedSearch.count") do
          post_auth saved_searches_path, @user, params: { saved_search: { query: "字" * 1000 }}, as: :json
        end

        assert_response 422
        assert_equal(["can't be more than 2500 bytes long"], response.parsed_body.dig("errors", "query"))
      end

      should "allow saving a search another user has already saved" do
        create(:saved_search, user: create(:user), query: "bkub")

        assert_difference("@user.saved_searches.count", 1) do
          post_auth saved_searches_path, @user, params: { saved_search: { query: "bkub" }}, as: :json
        end

        assert_response 201
      end

      should "escape HTML in the query in the notice" do
        post_auth saved_searches_path(format: :js), @user, params: { saved_search: { query: "<img src=x onerror=alert(1)>" }}

        assert_response :success
        assert_no_match(/<img/, response.body)
        assert_match(/&lt;img/, response.body)
      end
    end

    context "update action" do
      should "update the labels" do
        put_auth saved_search_path(@saved_search), @user, params: { saved_search: { label_string: "foo" }}
        assert_redirected_to saved_searches_path
        assert_equal(["foo"], @saved_search.reload.labels)
      end

      should "show a notice when updating the labels from the save search dialog" do
        put_auth saved_search_path(@saved_search, format: :js), @user, params: { saved_search: { label_string: "foo" }}

        assert_response :success
        assert_match(/Search updated/, response.body)
        assert_equal(["foo"], @saved_search.reload.labels)
      end

      should "show an error in the notice when the update from the save search dialog fails" do
        put_auth saved_search_path(@saved_search, format: :js), @user, params: { saved_search: { label_string: "x" * 101 }}

        assert_match(/more than 100 characters long/, response.body)
        assert_not_equal(["x" * 101], @saved_search.reload.labels)
      end

      should "return an error for a null query" do
        put_auth saved_search_path(@saved_search), @user, params: { saved_search: { query: nil }}, as: :json

        assert_response 422
        assert_not_nil(@saved_search.reload.query)
      end

      should "return 422 when changing the query to one the user saved at the same time" do
        create(:saved_search, user: @user, query: "bkub")
        SavedSearch.any_instance.stubs(:valid?).returns(true)

        put_auth saved_search_path(@saved_search), @user, params: { saved_search: { query: "bkub" }}, as: :json

        assert_response 422
        assert_equal("That record already exists.", response.parsed_body["message"])
        assert_not_equal("bkub", @saved_search.reload.query)
      end

      should "not allow users to update saved searches belonging to other users" do
        put_auth saved_search_path(@saved_search), create(:user), params: { saved_search: { label_string: "foo" }}
        assert_response 403
        assert_not_equal(["foo"], @saved_search.reload.labels)
      end
    end

    context "destroy action" do
      should "delete the saved search" do
        @saved_search = create(:saved_search, user: @user)
        assert_difference("SavedSearch.count", -1) do
          delete_auth saved_search_path(@saved_search), @user
          assert_redirected_to saved_searches_path
        end
      end

      should "not allow users to destroy saved searches belonging to other users" do
        @saved_search = create(:saved_search, user: @user)
        assert_difference("SavedSearch.count", 0) do
          delete_auth saved_search_path(@saved_search), create(:user)
          assert_response 403
        end
      end
    end
  end
end
