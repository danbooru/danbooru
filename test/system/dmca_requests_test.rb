require "application_system_test_case"

class DmcaRequestsSystemTest < ApplicationSystemTestCase
  run_in :chromium, :firefox, :webkit

  context "DMCA form:" do
    should "only allow submitting the form once it's filled in and the captcha is completed" do
      stub_captcha
      visit dmca_path
      assert_button "Submit", disabled: true

      wait_for_captcha
      assert_button "Submit", disabled: true

      find("#dmca_request_submitter_name").fill_in(with: "John Doe")
      find("#dmca_request_submitter_email").fill_in(with: "test@gmail.com")
      find("#dmca_request_infringing_urls").fill_in(with: "https://example.com/1.html")
      find("#dmca_request_original_urls").fill_in(with: "https://google.com/1.html")
      find("#dmca_request_signature").fill_in(with: "John Doe")
      find("#dmca_request_perjury_agree").check
      find("#dmca_request_good_faith_agree").check
      click_button "Submit", disabled: false

      # Wait for the confirmation page. The form disables the Submit button, which `assert_no_button` also accepts.
      assert_text "Your DMCA notice has been submitted"
      assert_no_button "Submit"
      assert_equal("John Doe", DmcaRequest.last.submitter_name)
    end
  end

  context "DMCA request page:" do
    should "ask for confirmation before banning the request's posts" do
      post = create(:post)
      dmca_request = create(:dmca_request, infringing_urls: Routes.post_url(post))
      fast_signin create(:superadmin_user), reauthenticate: true
      visit dmca_request_path(dmca_request)

      click_and_accept_confirm(find_button("Ban 1 post"), "Are you sure you want to ban 1 post?")

      assert_notice "Banning 1 post"
    end
  end
end
