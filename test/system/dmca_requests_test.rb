require "application_system_test_case"

class DmcaRequestsSystemTest < ApplicationSystemTestCase
  run_in :chromium, :firefox

  context "DMCA form:" do
    should "only allow submitting the form once it's filled in and the captcha is completed" do
      stub_captcha
      visit dmca_path
      assert_button "Submit", disabled: true

      wait_for_captcha
      assert_button "Submit", disabled: true

      find("#dmca_submitter_name").fill_in(with: "John Doe")
      find("#dmca_submitter_email").fill_in(with: "test@gmail.com")
      find("#dmca_infringing_urls").fill_in(with: "https://example.com/1.html")
      find("#dmca_original_urls").fill_in(with: "https://google.com/1.html")
      find("#dmca_signature").fill_in(with: "John Doe")
      find("#dmca_perjury_agree").check
      find("#dmca_good_faith_agree").check
      click_button "Submit", disabled: false

      assert_no_button "Submit"
      assert_equal("John Doe", DmcaRequest.last.submitter_name)
    end
  end
end
