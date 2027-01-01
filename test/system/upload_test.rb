require "application_system_test_case"

class UploadsSystemTest < ApplicationSystemTestCase
  run_in :chromium, :firefox, :webkit

  def upload_test_file
    attach_file(Rails.root.join("test/files/jpg/test.jpg").to_s) do
      find(".dropzone-container").click
    end

    assert_selector "#p-single-asset-upload"
  end

  def submit_url
    visit new_upload_path
    page.execute_script("Danbooru.Utility.upload_poll_delay = 10")
    fill_in "upload_source", with: "https://example.com"
    find("#upload_source").send_keys(:enter)
  end

  context "Uploads:" do
    setup do
      create(:tag, name: "1girl")
      @user = create(:user, favorite_tags: "1girl", created_at: 1.month.ago)
      fast_signin @user

      # Enable CSRF protection after signing in so uploads must send a valid CSRF token, like in production.
      ActionController::Base.any_instance.stubs(:allow_forgery_protection).returns(true)
    end

    should "upload a file and show the post form" do
      visit new_upload_path
      upload_test_file

      assert_selector "#form"
      assert_selector "input[type=radio][name='post[rating]']", visible: :all, minimum: 1
    end

    should "show a clickable link to open an issue when uploading a webpage from an unsupported site" do
      perform_enqueued_jobs do
        submit_url

        assert_selector "#notice a[href='#{Danbooru.config.source_code_url}/issues/new'][target='_blank']", text: "GitHub"
      end
    end

    should "fetch the source data for an upload from a custom domain" do
      upload = create(:completed_source_upload, uploader: @user, upload_media_assets: [build(
        :upload_media_asset,
        source_url: "https://blog.kakaocdn.net/dn/S2xgM/btsdPLPqB9a/dE5Z7C9TuybOkAUOL0btf0/img.jpg",
        page_url: "https://panchokworkshop.com/520",
        status: "active",
      )])

      visit upload_path(upload)
      click_link "Source"

      assert_selector ".source-data", text: "거친펜촉", wait: 30
      assert_field "Original title", with: "202110 Mask"
    end

    context "when creating the upload fails without an error message" do
      should "show an error if the server can't be reached" do
        stub_browser_request("**/uploads.json", &:abort)
        submit_url

        assert_notice "Upload failed. Try again."
        assert_selector "#upload_source:not([disabled])"
      end

      should "show an error if the server returns an HTML error page" do
        stub_browser_request("**/uploads.json", status: 502, contentType: "text/html", body: "<h1>Bad Gateway</h1>")
        submit_url

        assert_notice "Upload failed. Try again."
      end

      should "show an error if uploading a file returns an unexpected error" do
        stub_browser_request("**/uploads.json", status: 500, json: { success: false, message: "" })
        visit new_upload_path
        attach_file(Rails.root.join("test/files/jpg/test.jpg").to_s) { find(".dropzone-container").click }

        assert_notice "Upload failed. Try again."
      end
    end

    context "dropping a file" do
      should "show an error if the server returns an HTML error page" do
        stub_browser_request("**/uploads.json", status: 502, contentType: "text/html", body: "<h1>Bad Gateway</h1>")
        visit new_upload_path
        attach_file(Rails.root.join("test/files/jpg/test.jpg").to_s) { find(".dropzone-container").click }

        assert_notice "Upload failed. Try again."
      end

      should "show an error if the server can't be reached" do
        stub_browser_request("**/uploads.json", &:abort)
        visit new_upload_path
        attach_file(Rails.root.join("test/files/jpg/test.jpg").to_s) { find(".dropzone-container").click }

        assert_notice "Upload failed. Try again."
      end

      should "say why if the file type isn't supported" do
        visit new_upload_path
        attach_file(Rails.root.join("test/files/jpg/README.md").to_s) { find(".dropzone-container").click }

        assert_notice "You can't upload files of this type."
      end
    end

    context "an upload with several files" do
      setup do
        files = build_list(:upload_media_asset, 2, media_asset: nil, status: "pending")
        @upload = create(:upload, uploader: @user, status: "processing", media_asset_count: 2, upload_media_assets: files)
      end

      should "show an error and stop checking after several failures in a row" do
        polls = 0
        stub_browser_request("**/upload_media_assets.js*") do |route|
          polls += 1
          route.abort
        end
        visit upload_upload_media_assets_path(@upload)
        page.execute_script("Danbooru.Utility.upload_poll_delay = 10")

        assert_notice "Couldn't check if the files finished uploading. Reload the page to try again."
        page.evaluate_async_script("setTimeout(arguments[0], 200)") # Long enough for another check to be sent.
        assert_equal 5, polls
      end

      should "not check again after all the files are finished" do
        requests = []
        stub_browser_request("**/upload_media_assets.js*") { |route| requests << route }
        visit upload_upload_media_assets_path(@upload)
        page.execute_script("Danbooru.Utility.upload_poll_delay = 10")
        page.document.synchronize { requests.any? or raise Capybara::ExpectationNotMet, "The page didn't check the files" }

        @upload.upload_media_assets.each { |asset| asset.update!(status: "failed", error: "File is corrupt") }
        requests.first.continue

        assert_selector ".upload-media-asset-preview", text: "Failed", count: 2
        page.evaluate_async_script("setTimeout(arguments[0], 200)") # Long enough for another check to be sent.
        assert_equal 1, requests.size
      end

      should "show the finished files if a later check succeeds" do
        stub_browser_request("**/upload_media_assets.js*", times: 1, &:abort)
        visit upload_upload_media_assets_path(@upload)
        assert_selector ".upload-media-asset-loading", count: 2

        @upload.upload_media_assets.each { |asset| asset.update!(status: "failed", error: "File is corrupt") }
        assert_selector ".upload-media-asset-preview", text: "Failed", count: 2
        assert_no_selector ".upload-media-asset-loading"
      end
    end

    # The upload job isn't run here, so the page keeps polling the pending upload.
    context "when checking the upload's status fails" do
      should "show an error with a link to the upload after several failures in a row" do
        stub_browser_request("**/uploads/*.json", &:abort)
        submit_url

        link = find("#notice a", text: /upload #\d+/)
        assert_equal upload_path(Upload.last), URI(link[:href]).path
        assert_selector "#upload_source:not([disabled])"
        assert_no_selector ".file-upload-component .spinner-icon"
      end

      should "keep polling if the failures aren't in a row" do
        polls = 0
        stub_browser_request("**/uploads/*.json") do |route|
          polls += 1
          (polls % 3 == 0) ? route.continue : route.abort
        end
        submit_url

        page.document.synchronize(5) { polls >= 9 or raise Capybara::ExpectationNotMet, "The page stopped polling" }
        Upload.last.update!(status: "error", error: "File is corrupt")
        assert_notice "Upload failed: File is corrupt."
      end
    end

    context "after uploading a file" do
      setup do
        @upload = create(:completed_file_upload, uploader: @user)
        visit upload_path(@upload)
      end

      should "move the edit panel when a dock option is clicked" do
        assert_no_navigation do
          find(".popup-menu:has(#dock-left-link) .popup-menu-button").click
          click_link "Dock to Left"
        end

        assert_selector ".upload-container[data-dock='left']"
      end

      should "scroll to the error when posting the upload fails and the form is below a tall image" do
        page.current_window.resize_to(500, 800)
        asset = create(:upload_media_asset, upload: build(:upload, uploader: @user, status: "completed", media_asset_count: 1), media_asset: MediaAsset.upload!("test/files/jpg/test-grey-rgb-profile-2.jpg"), status: :active)

        visit upload_path(asset.upload)
        fill_in "post_tag_string", with: "rating:q parent:abc"
        click_button "Post"

        error = find(".notice-error", text: "Could not update parent")
        page.document.synchronize(errors: [Minitest::Assertion]) do
          assert_operator error.evaluate_script("this.getBoundingClientRect().bottom"), :<=, page.evaluate_script("window.innerHeight")
        end
      end

      should "open and close the tag edit dialog and keep it open if rating is missing on submit" do
        image_width = find(".upload-image-container").evaluate_script("this.offsetWidth")
        find(".popup-menu:has(#open-edit-dialog) .popup-menu-button").click
        click_link "Open window"

        assert_selector "dialog#edit-dialog .dialog-title", text: "Edit tags"
        assert_selector "dialog#edit-dialog #form"
        assert_hidden "dialog#edit-dialog .docking-menu-tab"
        assert_operator find(".upload-image-container").evaluate_script("this.offsetWidth"), :>, image_width

        fill_in "post_tag_string", with: "tagme"
        within("dialog#edit-dialog") { click_button "Post" }
        assert_notice "Rating not selected"
        assert_selector "dialog#edit-dialog #form"

        find("dialog#edit-dialog .dialog-close-button").click
        assert_no_selector "dialog#edit-dialog"
        assert_selector ".upload-edit-container #form"
        assert_visible ".upload-container .docking-menu-tab"
        assert_equal image_width, find(".upload-image-container").evaluate_script("this.offsetWidth")
      end

      should "show the rating help when the help icon is clicked" do
        assert_no_navigation { find(".help-tooltip-link").click }

        assert_selector ".tippy-box .help-tooltip-content"
      end

      should "load the iqdb results" do
        click_link "Similar"

        assert_visible "#iqdb-similar"
      end

      should "show the number of similar images" do
        post = create(:post)
        IqdbClient.any_instance.stubs(:search).returns([{ "post_id" => post.id, "score" => 90, "post" => post }.with_indifferent_access])
        visit upload_path(@upload)

        assert_selector "a.tab.similar-tab", text: /Similar\s*1/
        click_link "Similar"
        assert_visible "#iqdb-similar #{post_selector(post)}"
      end

      should "show an error when the iqdb results fail to load" do
        stub_browser_request("**/iqdb_queries.js*", status: 500, body: "")
        visit upload_path(@upload)

        assert_notice "Couldn't load the similar images. Reload the page to try again."
      end

      should "show an error without submitting the form if the rating is not selected" do
        fill_in "post_tag_string", with: "tagme"

        assert_no_difference("Post.count") do
          assert_no_navigation { click_button "Post" }
          assert_notice "Rating not selected"
        end

        assert_selector ".post_rating.field_with_errors"

        find(".post_rating label", text: "General").click
        click_button "Post"

        assert_selector "#c-posts #a-show"
        assert_equal "g", Post.last.rating
      end

      should "submit the form if the rating is given in the tags" do
        fill_in "post_tag_string", with: "tagme rating:g"
        click_button "Post"

        assert_selector "#c-posts #a-show"
        assert_equal "g", Post.last.rating
      end

      should "add a related tag to the tag box and count it when clicked" do
        fill_in "post_tag_string", with: "tagme"
        assert_selector ".tag-count", exact_text: "1 / 20 tags"

        find("#related-tags-container .frequent-related-tags-column a[data-tag-name='1girl']").click
        assert_equal "tagme 1girl ", find_field("post_tag_string").value
        assert_selector ".tag-count", exact_text: "2 / 20 tags"
      end

      should "show an error without submitting the form if the tags don't contain a rating" do
        fill_in "post_tag_string", with: "tagme rating: blarating:g"

        assert_no_difference("Post.count") do
          assert_no_navigation { click_button "Post" }
          assert_notice "Rating not selected"
        end
      end

      should "submit the form if the rating is selected" do
        fill_in "post_tag_string", with: "tagme"
        find(".post_rating label", text: "Sensitive").click
        click_button "Post"

        assert_selector "#c-posts #a-show"
        assert_equal "s", Post.last.rating
      end

      should "show the artist commentary fields under the Source tab" do
        click_link "Source"

        assert_selector "#post_artist_commentary_original_title"
        assert_selector "#post_artist_commentary_original_description"
      end
    end

    context "when the source has long tags" do
      should "wrap the tags on spaces in the Source tab" do
        tag = "i redownloaded ibispaint x on my phone. it feels more comfortable to use than i remember."
        Source::Extractor::Null.any_instance.stubs(:tags).returns([[tag, "https://example.com/tagged/#{tag}"]])
        upload = create(:completed_file_upload, uploader: @user, upload_media_assets: [build(:upload_media_asset, media_asset: build(:media_asset, file: "test/files/jpg/test.jpg"), source_url: "https://example.com/file.jpg", status: "active")])

        page.current_window.resize_to(500, 900)
        visit upload_path(upload)
        click_link "Source"
        assert_selector ".source-data-tag", text: tag

        # The top of each character in the tag. A line break between two non-space characters means a word was split.
        tops = page.evaluate_script(<<~JS)
          (() => {
            const node = document.querySelector(".source-data-tag").firstChild, range = document.createRange();
            return [...node.textContent].map((_, i) => { range.setStart(node, i); range.setEnd(node, i + 1); return range.getClientRects()[0].top; });
          })()
        JS
        word_splits = tops.each_index.select { |i| i > 0 && tops[i] > tops[i - 1] && tag[i] != " " && tag[i - 1] != " " }

        assert_operator tops.uniq.size, :>, 1, "the tag should wrap onto multiple lines"
        assert_equal [], word_splits.map { |i| tag[i - 3, 6] }
      end
    end

    context "when the upload has multiple pixel-perfect duplicates" do
      should "open the Similar tab when the duplicate warning is clicked" do
        upload = create(:completed_file_upload, uploader: @user)
        2.times { create(:post, media_asset: build(:media_asset, pixel_hash: upload.media_assets.first.pixel_hash)) }
        visit upload_path(upload)

        click_link "Pixel-Perfect Duplicate"

        assert_selector ".tab-panel.similar-tab.active-tab"
        assert_selector "a.tab.similar-tab.active-tab"
        assert_current_path upload_path(upload)
      end
    end
  end
end
