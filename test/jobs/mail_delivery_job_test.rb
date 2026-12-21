require "test_helper"

class MailDeliveryJobTest < ActiveJob::TestCase
  context "MailDeliveryJob" do
    should "retry if the mail server can't be reached or is busy" do
      user = create(:user, email_address: build(:email_address))
      deliveries = Mail::TestMailer.any_instance.stubs(:deliver!)
      deliveries.raises(Errno::ECONNREFUSED).then.raises(SocketError).then.raises(Net::SMTPServerBusy, "450 Try again later").then.returns(nil)

      perform_enqueued_jobs { UserMailer.password_reset(user).deliver_later }

      assert_performed_jobs(4, only: MailDeliveryJob)
    end

    should "not retry if the mail server rejects the email" do
      user = create(:user, email_address: build(:email_address))
      Mail::TestMailer.any_instance.stubs(:deliver!).raises(Net::SMTPFatalError, "550 User unknown")

      UserMailer.password_reset(user).deliver_later
      assert_raises(Net::SMTPFatalError) { perform_enqueued_jobs }

      assert_performed_jobs(1, only: MailDeliveryJob)
    end

    should "not retry if the connection is dropped while sending" do
      user = create(:user, email_address: build(:email_address))
      Mail::TestMailer.any_instance.stubs(:deliver!).raises(Errno::ECONNRESET)

      UserMailer.password_reset(user).deliver_later
      assert_raises(Errno::ECONNRESET) { perform_enqueued_jobs }

      assert_performed_jobs(1, only: MailDeliveryJob)
    end
  end
end
