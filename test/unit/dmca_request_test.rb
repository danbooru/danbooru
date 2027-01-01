require "test_helper"

class DmcaRequestTest < ActiveSupport::TestCase
  context "A DMCA request" do
    context "on a site with its own domains" do
      setup do
        Danbooru.config.stubs(:canonical_url).returns("https://booru.example.com")
        Danbooru.config.stubs(:alternate_domains).returns(["Alt.Example.com"])
        Danbooru.config.stubs(:storage_manager).returns(StorageManager::Local.new(base_url: "https://cdn.example.com/data", base_dir: Dir.tmpdir))
      end

      should "save the URLs on the site's domains from the infringing URLs" do
        dmca_request = create(:dmca_request, infringing_urls: <<~EOS)
          https://booru.example.com/posts/1234
          https://booru.example.com/posts/1234
          https://BOORU.example.com/posts/5678
          https://alt.example.com/posts/1234
          https://cdn.example.com/data/original/8d/81/8d819da4871c3ca39f428999df8220ce.jpg
          https://danbooru.donmai.us/posts/1234
          https://cdn.donmai.us/original/8d/81/8d819da4871c3ca39f428999df8220ce.jpg
          https://example.com/1.html
          https://booru.example.com.evil.com/posts/1234
          javascript:alert(1)
        EOS

        assert_equal(%w[
          https://booru.example.com/posts/1234
          https://BOORU.example.com/posts/5678
          https://alt.example.com/posts/1234
          https://cdn.example.com/data/original/8d/81/8d819da4871c3ca39f428999df8220ce.jpg
        ], dmca_request.danbooru_urls)
      end

      should "save the IDs of the posts in the site's URLs" do
        post1 = create(:post)
        post2 = create(:post)
        post3 = create(:post)
        post4 = create(:post)
        dmca_request = create(:dmca_request, infringing_urls: <<~EOS)
          (https://booru.example.com/posts/#{post1.id})
          https://booru.example.com/posts/#{post1.id}?q=touhou
          https://cdn.example.com/data/original/#{post2.md5[0..1]}/#{post2.md5[2..3]}/#{post2.md5.upcase}.jpg,
          https://booru.example.com/posts?md5=#{post2.md5}
          https://alt.example.com/media_assets/#{post3.media_asset.id}
          https://alt.example.com/media_assets/99999999999999999999
          https://booru.example.com/posts/999999999
          https://booru.example.com/posts/99999999999999999999
          https://booru.example.com/00000000000000000000000000000000.jpg
          https://cdn.example.com/data/original/00/00/00000000000000000000000000000000.jpg
          https://danbooru.donmai.us/posts/#{post4.id}
          https://example.com/posts/#{post4.id}
        EOS

        assert_equal([post1.id, post2.id, post3.id], dmca_request.post_ids)
        assert_equal([post1, post2, post3], dmca_request.posts.order(:id).to_a)
      end

      should "be searchable by post ID" do
        post = create(:post)
        dmca_request = create(:dmca_request, infringing_urls: "https://booru.example.com/posts/#{post.id}")
        create(:dmca_request)

        assert_equal([dmca_request], DmcaRequest.search({ post_ids_include_any: post.id.to_s }, create(:superadmin_user)).to_a)
      end
    end

    should "save no URLs or post IDs when there are none from this site" do
      dmca_request = create(:dmca_request)

      assert_equal([], dmca_request.danbooru_urls)
      assert_equal([], dmca_request.post_ids)
    end

    should "encrypt the personal info in the database" do
      dmca_request = create(:dmca_request, submitter_name: "John Doe", submitter_email: "test@gmail.com", address: "123 Fake Street", proof: "source: me", signature: "John Doe")
      row = DmcaRequest.connection.select_one("SELECT submitter_name, submitter_email, address, proof, signature FROM dmca_requests WHERE id = #{dmca_request.id}")

      assert_equal(["John Doe", Danbooru::EmailAddress.new("test@gmail.com"), "123 Fake Street", "source: me", "John Doe"], dmca_request.reload.values_at(:submitter_name, :submitter_email, :address, :proof, :signature))
      row.each_value { |value| assert_no_match(/John Doe|test@gmail\.com|123 Fake Street|source: me/, value) }
    end

    should "filter personal info from inspect" do
      dmca_request = create(:dmca_request, submitter_name: "John Doe", submitter_email: "test@gmail.com", address: "123 Fake Street", proof: "source: me", signature: "John Sig")

      assert_no_match(/John Doe|test@gmail\.com|123 Fake Street|source: me|John Sig/, dmca_request.inspect)
    end

    context "when created" do
      setup do
        ActionMailer::Base.deliveries.clear
      end

      should "email the complaint and a confirmation to the submitter" do
        dmca_request = create(:dmca_request)
        perform_enqueued_jobs

        assert_equal([[dmca_request.submitter_email.to_s], [Danbooru.config.dmca_email]], ActionMailer::Base.deliveries.map(&:to))
      end

      should "email a submitter whose gmail address is only a subaddress" do
        dmca_request = create(:dmca_request, submitter_email: "+x@gmail.com")
        perform_enqueued_jobs

        assert_equal([["+x@gmail.com"], [Danbooru.config.dmca_email]], ActionMailer::Base.deliveries.map(&:to))
      end

      should "not email anything if the request isn't saved" do
        assert_equal(false, build(:dmca_request, perjury_agree: false).save)
        assert_no_enqueued_jobs(only: ActionMailer::MailDeliveryJob)
      end
    end

    context "during validation" do
      subject { build(:dmca_request) }

      should_not allow_values(nil, "", " \n ", "\u200B").for(:submitter_name).with_message("can't be blank")
      should_not allow_values(nil, "", " \n ", "\u200B").for(:signature).with_message("can't be blank")
      should_not allow_values(nil, "", " \n ", "\u200B").for(:infringing_urls).with_message("can't be blank")
      should_not allow_values(nil, "", " \n ", "\u200B").for(:original_urls).with_message("can't be blank")
      should_not allow_values(nil, "", " \n ").for(:submitter_email).with_message("can't be blank")
      should allow_values(nil, "").for(:address)
      should allow_values(nil, "").for(:proof)

      should validate_length_of(:submitter_name).is_at_most(200)
      should validate_length_of(:signature).is_at_most(200)
      should validate_length_of(:address).is_at_most(1000)
      should validate_length_of(:proof).is_at_most(10_000)
      should validate_length_of(:infringing_urls).is_at_most(50_000)
      should validate_length_of(:original_urls).is_at_most(50_000)

      should_not allow_values("not an email", "\u200B", "<a@gmail.com>", "a@localhost", "#{"a" * 250}@gmail.com").for(:submitter_email).with_message("is invalid")
      should_not allow_values("a@gmail.com, b@gmail.com", "a@gmail.com\nBcc: b@gmail.com").for(:submitter_email).with_message("is invalid")

      should allow_values(true, "1").for(:perjury_agree)
      should allow_values(true, "1").for(:good_faith_agree)
      should_not allow_values(false, nil, "0", "false").for(:perjury_agree).with_message("must be accepted")
      should_not allow_values(false, nil, "0", "false").for(:good_faith_agree).with_message("must be accepted")

      should "have readable error messages" do
        dmca_request = build(:dmca_request, infringing_urls: "", original_urls: "", perjury_agree: false, good_faith_agree: false).tap(&:validate)

        assert_includes(dmca_request.errors.full_messages, "Infringing URLs can't be blank")
        assert_includes(dmca_request.errors.full_messages, "Original URLs can't be blank")
        assert_includes(dmca_request.errors.full_messages, "Perjury statement must be accepted")
        assert_includes(dmca_request.errors.full_messages, "Good faith statement must be accepted")
      end

      should "normalize line breaks in multi-line fields" do
        dmca_request = create(:dmca_request, address: "1 Street\r\nCity", proof: "a\r\nb", infringing_urls: "https://example.com/1\r\nhttps://example.com/2", original_urls: "https://example.com/3\r\nhttps://example.com/4")

        assert_equal(["1 Street\nCity", "a\nb", "https://example.com/1\nhttps://example.com/2", "https://example.com/3\nhttps://example.com/4"], dmca_request.values_at(:address, :proof, :infringing_urls, :original_urls))
      end

      should "count CRLF line breaks as one character in the length limit" do
        assert_equal(true, build(:dmca_request, address: "#{"x" * 499}\r\n#{"x" * 500}").valid?)
      end

      should "allow updating the status of requests that wouldn't pass the current validations" do
        dmca_request = create(:dmca_request)
        Danbooru::EmailAddress.stubs(:is_valid?).returns(false)

        assert_equal(true, dmca_request.update(status: :handled, updater: create(:superadmin_user)))
      end

      should "validate the request's contents on update" do
        dmca_request = create(:dmca_request)

        assert_equal(false, dmca_request.update(address: "a" * 1001, proof: "a" * 10_001, infringing_urls: "", original_urls: "a" * 50_001))
        assert_equal(["is too long (maximum is 1000 characters)"], dmca_request.errors[:address])
        assert_equal(["is too long (maximum is 10000 characters)"], dmca_request.errors[:proof])
        assert_equal(["can't be blank"], dmca_request.errors[:infringing_urls])
        assert_equal(["is too long (maximum is 50000 characters)"], dmca_request.errors[:original_urls])
      end

      should "strip Unicode spaces around the email address" do
        dmca_request = create(:dmca_request, submitter_email: "\u3000test@gmail.com\u00A0")
        assert_equal(Danbooru::EmailAddress.new("test@gmail.com"), dmca_request.submitter_email)
      end

      should "normalize email case and name unicode for exact search" do
        dmca_request = create(:dmca_request, submitter_name: "Cafe\u0301", submitter_email: " MixedCase@Gmail.com\n")

        assert_equal("Café", dmca_request.submitter_name)
        assert_equal(Danbooru::EmailAddress.new("mixedcase@gmail.com"), dmca_request.submitter_email)
        assert_equal(Danbooru::EmailAddress.new("mixedcase@gmail.com"), dmca_request.reload.submitter_email)
        assert_equal([dmca_request], DmcaRequest.where(submitter_name: "Café").to_a)
        assert_equal([dmca_request], DmcaRequest.where(submitter_name: "Cafe\u0301").to_a)
        assert_equal([dmca_request], DmcaRequest.where(submitter_email: "MIXEDCASE@gmail.com").to_a)
      end

      should "only allow the IDs of existing posts" do
        post = create(:post)
        dmca_request = create(:dmca_request)

        assert_equal(true, dmca_request.update(post_ids: [post.id]))

        assert_equal(false, dmca_request.update(post_ids: [post.id, 0]))
        assert_equal(["Can't add posts that don't exist: 0"], dmca_request.errors.full_messages)

        assert_equal(false, dmca_request.update(post_ids: ["1abc"]))
        assert_equal(["Post ids must only contain post IDs"], dmca_request.errors.full_messages)
      end
    end

    context "when the status is changed" do
      should "require the user who changed it" do
        dmca_request = create(:dmca_request)

        assert_equal(false, dmca_request.update(status: :handled))
        assert_equal(["can't be blank"], dmca_request.errors[:updater])
        assert_equal("pending", dmca_request.reload.status)
        assert_equal(0, ModAction.count)
      end
    end

    context "when banning its posts" do
      setup do
        @superadmin = create(:superadmin_user)
        @dmca_request = create(:dmca_request, infringing_urls: Routes.post_url(create(:post)))
      end

      should "queue a job to ban the posts as the user who banned them" do
        assert_enqueued_with(job: BanDmcaRequestPostsJob, args: [@dmca_request, @superadmin]) do
          @dmca_request.ban_posts(@superadmin)
        end
      end

      should "not ban the posts of a rejected request" do
        @dmca_request.update!(status: :rejected, updater: @superadmin)

        @dmca_request.ban_posts(@superadmin)
        assert_equal(["Posts can't be banned from a rejected DMCA request"], @dmca_request.errors[:base])
        assert_no_enqueued_jobs(only: BanDmcaRequestPostsJob)
      end
    end

    context "when pruned" do
      setup do
        @old_handled = create(:dmca_request, status: :handled, created_at: DmcaRequest::PERSONAL_INFO_RETENTION.ago - 1.day)
        @old_rejected = create(:dmca_request, status: :rejected, created_at: DmcaRequest::PERSONAL_INFO_RETENTION.ago - 1.day)
        @old_pending = create(:dmca_request, status: :pending, created_at: DmcaRequest::PERSONAL_INFO_RETENTION.ago - 1.day)
        @boundary_handled = create(:dmca_request, status: :handled, created_at: DmcaRequest::PERSONAL_INFO_RETENTION.ago + 1.minute)
        @new_handled = create(:dmca_request, status: :handled)

        DmcaRequest.prune!
      end

      should "redact the personal info of old handled or rejected requests" do
        [@old_handled, @old_rejected].each do |dmca_request|
          dmca_request.reload

          assert_equal([nil, nil, nil, nil, nil], dmca_request.values_at(:submitter_name, :submitter_email, :address, :proof, :signature))
          assert_equal(true, dmca_request.redacted?)
          assert_equal("https://example.com/1.html\nhttps://example.com/2.html", dmca_request.infringing_urls)
          assert_equal("https://google.com/1.html\nhttps://google.com/2.html", dmca_request.original_urls)
        end

        previous_updated_at = @old_handled.updated_at
        travel 1.minute do
          DmcaRequest.prune!
        end
        assert_equal(previous_updated_at, @old_handled.reload.updated_at)
      end

      should "keep the personal info of pending or recent requests" do
        assert_equal("John Doe", @old_pending.reload.submitter_name)
        assert_equal("John Doe", @boundary_handled.reload.submitter_name)
        assert_equal("John Doe", @new_handled.reload.submitter_name)
      end

      should "find resolved requests" do
        assert_equal([@old_handled, @old_rejected, @boundary_handled, @new_handled].sort_by(&:id), DmcaRequest.resolved.order(:id).to_a)
      end

      should "find requests past the retention period" do
        assert_equal([@old_handled, @old_rejected, @old_pending].sort_by(&:id), DmcaRequest.past_retention.order(:id).to_a)
      end

      should "find resolved, unredacted requests past the retention period as redactable" do
        old_handled = create(:dmca_request, status: :handled, created_at: DmcaRequest::PERSONAL_INFO_RETENTION.ago - 1.day)

        assert_equal([old_handled], DmcaRequest.redactable.to_a)
      end

      should "find redacted and unredacted requests" do
        assert_equal([@old_handled, @old_rejected].sort_by(&:id), DmcaRequest.redacted.order(:id).to_a)
        assert_equal([@old_pending, @boundary_handled, @new_handled].sort_by(&:id), DmcaRequest.unredacted.order(:id).to_a)
      end
    end
  end
end
