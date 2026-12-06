require "application_system_test_case"

class UploadsSystemTest < ApplicationSystemTestCase
  run_in :chromium, :firefox

  def upload_test_file
    attach_file(Rails.root.join("test/files/jpg/test.jpg").to_s) do
      find(".dropzone-container").click
    end

    assert_selector "#p-single-asset-upload"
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
        visit new_upload_path
        fill_in "upload_source", with: "https://example.com"
        find("#upload_source").send_keys(:enter)

        assert_selector "#notice a[href='#{Danbooru.config.issues_url}/new'][target='_blank']", text: "GitHub"
      end
    end

    context "after uploading a file" do
      setup do
        @upload = create(:completed_file_upload, uploader: @user)
        visit upload_path(@upload)
      end

      should "load the related tags and add a clicked tag to the tag box when clicked" do
        assert_selector "#related-tags-container .frequent-related-tags-column a[data-tag-name='1girl']"

        find("#related-tags-container .frequent-related-tags-column a[data-tag-name='1girl']").click

        assert_includes find_field("post_tag_string").value.split, "1girl"
      end

      should "remove a related tag from the tag box when clicked again" do
        assert_selector "#related-tags-container .frequent-related-tags-column a[data-tag-name='1girl']"

        fill_in "post_tag_string", with: "1girls 1girl solo_1girl"
        find("#related-tags-container .frequent-related-tags-column a[data-tag-name='1girl']").click

        assert_equal "1girls solo_1girl ", find_field("post_tag_string").value
      end

      should "open the related tags header link in a new tab when ctrl+clicked" do
        fill_in "post_tag_string", with: "1girl"
        assert_selector ".related-tags-current-tag[href='/posts?tags=1girl']"

        window = window_opened_by { find(".related-tags-current-tag").click(:control) }
        within_window(window) { assert_current_path posts_path(tags: "1girl") }
      end

      should "collapse and expand the related tags when the header is clicked" do
        create_list(:post, 2, tag_string: "1girl solo")
        fill_in "post_tag_string", with: "1girl"
        find(".related-tags-current-tag").click
        assert_visible ".general-related-tags-column .related-tags-body"

        find(".general-related-tags-column .related-tags-header").click
        assert_hidden ".general-related-tags-column .related-tags-body"

        find(".general-related-tags-column .related-tags-header").click
        assert_visible ".general-related-tags-column .related-tags-body"
      end

      should "not follow the related tags header link when clicked" do
        fill_in "post_tag_string", with: "1girl"
        assert_selector ".related-tags-current-tag[href='/posts?tags=1girl']"

        assert_no_navigation { find(".related-tags-current-tag").click }
      end

      should "move the edit panel when a dock option is clicked" do
        assert_no_navigation do
          find(".popup-menu:has(#dock-left-link) .popup-menu-button").click
          click_link "Dock to Left"
        end

        assert_selector ".upload-container[data-dock='left']"
      end

      should "open and close the tag edit dialog and keep it open if rating is missing on submit" do
        find(".popup-menu:has(#open-edit-dialog) .popup-menu-button").click
        click_link "Open window"

        assert_selector "dialog#edit-dialog .dialog-title", text: "Edit tags"
        assert_selector "dialog#edit-dialog #form"
        assert_hidden "dialog#edit-dialog .docking-menu-tab"

        fill_in "post_tag_string", with: "tagme"
        within("dialog#edit-dialog") { click_button "Post" }
        assert_notice "Rating not selected"
        assert_selector "dialog#edit-dialog #form"

        find("dialog#edit-dialog .dialog-close-button").click
        assert_no_selector "dialog#edit-dialog"
        assert_selector ".upload-edit-container #form"
        assert_visible ".upload-container .docking-menu-tab"
      end

      should "show the rating help when the help icon is clicked" do
        assert_no_navigation { find(".help-tooltip-link").click }

        assert_selector ".tippy-box .help-tooltip-content"
      end

      should "load the iqdb results" do
        click_link "Similar"

        assert_visible "#iqdb-similar"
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
