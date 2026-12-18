require "application_system_test_case"

class FlashPlayerSystemTest < ApplicationSystemTestCase
  run_in :chromium, :firefox, :webkit

  context "Flash player:" do
    setup do
      MediaAsset.stubs(:validate_media_file!)
      @post = create(:post_with_file, filename: "swf/compressed.swf")
    end

    should "play the file in a sandboxed iframe with an opaque origin" do
      visit post_path(@post)

      within_frame(find("iframe.flash-player")) do
        assert_selector "ruffle-player"
        assert_equal("null", evaluate_script("window.origin"))
        # readyState 2 means the SWF finished loading. Ruffle compiles its WebAssembly first, which is slow on a busy machine.
        page.document.synchronize(15) { evaluate_script("document.querySelector('ruffle-player').readyState") == 2 or raise Capybara::ExpectationNotMet }
      end
    end

    should "be able to go fullscreen and autoplay" do
      visit post_path(@post)

      within_frame(find("iframe.flash-player")) do
        assert_equal(true, evaluate_script("document.fullscreenEnabled"))
        # Only Chromium has a way to check whether autoplay is allowed.
        assert_equal(true, evaluate_script("document.featurePolicy.allowsFeature('autoplay')")) if browser_name == "Chromium"
      end
    end

    should "play the file without violating the Content-Security-Policy" do
      record_csp_violations
      visit post_path(@post)

      # The srcdoc iframe inherits the page's policy and reports its own violations, so check both.
      within_frame(find("iframe.flash-player")) do
        page.document.synchronize(15) { evaluate_script("document.querySelector('ruffle-player')?.readyState") == 2 or raise Capybara::ExpectationNotMet }
        assert_no_csp_violations
      end

      assert_no_csp_violations
    end
  end
end
