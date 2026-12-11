require "application_system_test_case"

class PermissionsPolicySystemTest < ApplicationSystemTestCase
  run_in :chromium

  context "The Permissions-Policy" do
    should "block browser features the site doesn't use" do
      # Grant these permissions so that only the policy can block them.
      page.driver.with_playwright_page { |playwright_page| playwright_page.context.grant_permissions(%w[camera microphone geolocation]) }
      visit root_path

      errors = evaluate_script(<<~JS)
        (async () => {
          // Return the error from using a feature, or "allowed" if it works or is still waiting for the user after a second.
          const tryFeature = async (useFeature) => {
            try {
              await Promise.race([useFeature(), new Promise(resolve => setTimeout(resolve, 1000))]);
              return "allowed";
            } catch (error) {
              return error.name ?? error.message;
            }
          };

          return {
            "accelerometer": await tryFeature(() => new Accelerometer()),
            "bluetooth": await tryFeature(() => navigator.bluetooth.requestDevice({ acceptAllDevices: true })),
            "camera": await tryFeature(() => navigator.mediaDevices.getUserMedia({ video: true })),
            "display-capture": await tryFeature(() => navigator.mediaDevices.getDisplayMedia()),
            "geolocation": await tryFeature(() => new Promise((resolve, reject) => navigator.geolocation.getCurrentPosition(resolve, reject))),
            "gyroscope": await tryFeature(() => new Gyroscope()),
            "hid": await tryFeature(() => navigator.hid.getDevices()),
            "magnetometer": await tryFeature(() => new Magnetometer()),
            "microphone": await tryFeature(() => navigator.mediaDevices.getUserMedia({ audio: true })),
            "midi": await tryFeature(() => navigator.requestMIDIAccess()),
            "payment": await tryFeature(() => new PaymentRequest([{ supportedMethods: "https://example.com" }], { total: { label: "Total", amount: { currency: "USD", value: "1" }}})),
            "serial": await tryFeature(() => navigator.serial.getPorts()),
            "usb": await tryFeature(() => navigator.usb.getDevices()),
          };
        })()
      JS

      expected_errors = {
        "accelerometer" => "SecurityError",
        "bluetooth" => "SecurityError",
        "camera" => "NotAllowedError",
        "display-capture" => "NotAllowedError",
        "geolocation" => "Geolocation has been disabled in this document by permissions policy.",
        "gyroscope" => "SecurityError",
        "hid" => "SecurityError",
        "magnetometer" => "SecurityError",
        "microphone" => "NotAllowedError",
        "midi" => "SecurityError",
        "payment" => "SecurityError",
        "serial" => "SecurityError",
        "usb" => "SecurityError",
      }
      assert_equal(expected_errors, errors)
    end
  end
end
