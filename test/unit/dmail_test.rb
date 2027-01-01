require "test_helper"

class DmailTest < ActiveSupport::TestCase
  context "A dmail" do
    setup do
      @user = create(:user)
      CurrentUser.user = @user
    end

    teardown do
      CurrentUser.user = nil
    end

    context "search" do
      should "return results based on title contents" do
        dmail = create(:dmail, title: "xxx", owner: @user)

        assert_search_equals(dmail, title_matches: "x*")
        assert_search_equals(dmail, title_matches: "X*")
        assert_search_equals(dmail, message_matches: "xxx")
        assert_search_equals([], message_matches: "aaa")
      end

      should "return results based on body contents" do
        dmail = create(:dmail, body: "xxx", owner: @user)

        assert_search_equals(dmail, message_matches: "xxx")
        assert_search_equals([], message_matches: "aaa")
      end
    end

    should "parse user names" do
      dmail = build(:dmail, owner: @user)
      dmail.to_id = nil
      dmail.to_name = @user.name
      assert(dmail.to_id == @user.id)
    end

    should "construct a response" do
      dmail = create(:dmail, owner: @user)
      response = dmail.build_response
      assert_equal("Re: #{dmail.title}", response.title)
      assert_equal(dmail.from_id, response.to_id)
      assert_equal(dmail.to_id, response.from_id)
    end

    should "not add another Re: to the title when replying to a reply" do
      dmail = create(:dmail, owner: @user, title: "Re: hello")

      assert_equal("Re: hello", dmail.build_response.title)
    end

    should "leave the recipient blank when forwarding" do
      dmail = create(:dmail, owner: @user)

      assert_nil(dmail.build_response(forward: true).to_id)
    end

    should "only create one copy when sent to yourself" do
      assert_difference("Dmail.count", 1) do
        Dmail.create_split(from: @user, to: @user, title: "foo", body: "foo")
      end

      assert_equal(0, @user.reload.unread_dmail_count)
    end

    should "add Re: when replying to a title that contains Re: but isn't a reply" do
      assert_equal("Re: Question about Re:Zero", build(:dmail, title: "Question about Re:Zero").build_response.title)
      assert_equal("Re: Re:Zero tags", build(:dmail, title: "Re:Zero tags").build_response.title)
    end

    should "truncate the title of a response to fit within the length limit" do
      dmail = create(:dmail, owner: @user, title: "a" * 200)
      response = dmail.build_response
      assert_equal("Re: #{"a" * 193}...", response.title)
    end

    should "create a copy for each user" do
      @new_user = create(:user)
      assert_difference("Dmail.count", 2) do
        Dmail.create_split(from: CurrentUser.user, to: @new_user, title: "foo", body: "foo")
      end
    end

    should "notify the recipient he has mail" do
      recipient = create(:user)

      create(:dmail, owner: recipient, to: recipient)
      assert_equal(1, recipient.reload.unread_dmail_count)

      recipient.dmails.unread.last.update!(is_read: true)
      assert_equal(0, recipient.reload.unread_dmail_count)
    end

    context "that is automated" do
      setup do
        @bot = create(:user)
        User.stubs(:system).returns(@bot)
      end

      should "only create a copy for the recipient" do
        Dmail.create_automated(to: @user, title: "test", body: "test")

        assert_equal(true, @user.dmails.exists?(from: @bot, title: "test", body: "test"))
        assert_equal(false, @bot.dmails.exists?(from: @bot, title: "test", body: "test"))
      end

      should "raise an error if the dmail is invalid" do
        assert_raises(ActiveRecord::RecordInvalid) do
          Dmail.create_automated(to_name: "this_name_does_not_exist", title: "test", body: "test")
        end
      end
    end

    context "destroying a dmail" do
      setup do
        @recipient = create(:user)
        @dmail = Dmail.create_split(from: @user, to: @recipient, title: "foo", body: "foo")
        @modreport = create(:moderation_report, model: @dmail)
      end

      should "update both users' unread dmail counts" do
        assert_equal(0, @user.reload.unread_dmail_count)
        assert_equal(1, @recipient.reload.unread_dmail_count)

        @user.dmails.last.destroy!
        @recipient.dmails.last.destroy!

        assert_equal(0, @user.reload.unread_dmail_count)
        assert_equal(0, @recipient.reload.unread_dmail_count)
      end

      should "destroy any associated moderation reports" do
        assert_equal(1, @dmail.moderation_reports.count)
        @dmail.destroy!
        assert_equal(0, @dmail.moderation_reports.count)
      end
    end

    context "during validation" do
      subject { build(:dmail) }

      should_not allow_value("").for(:title)
      should_not allow_value(" ").for(:title)
      should_not allow_value("\u200B").for(:title)
      should validate_length_of(:title).is_at_most(200)
      should_not allow_value("").for(:body)
      should_not allow_value(" ").for(:body)
      should_not allow_value("\u200B").for(:body)
      should validate_length_of(:body).is_at_most(50_000)
      should_not allow_value(nil).for(:to)
      should_not allow_value(nil).for(:from)
      should_not allow_value(nil).for(:owner)
      should_not allow_value((["!post #1"] * 10).join("\n")).for(:body)

      should_not allow_values(nil, "no").for(:is_read).with_message("must be true or false")
      should_not allow_values(nil, "no").for(:is_deleted).with_message("must be true or false")

      should "not allow more than #{DText::MAX_TAG_REQUEST_EMBEDS} tag request embeds" do
        valid_body = "[bur:1]\n[ta:2]\n[ti:3]"
        assert_equal(true, build(:dmail, body: valid_body).valid?)

        invalid_dmail = build(:dmail, body: "#{valid_body}\n[bur:4]").tap(&:validate)
        assert_includes(invalid_dmail.errors[:body], "can't include more than #{DText::MAX_TAG_REQUEST_EMBEDS} [bur], [ta], or [ti] embeds")
      end

      should "not allow more than #{Dmail::MAX_LINKS} links" do
        valid_body = (1..Dmail::MAX_LINKS).map { |i| "[[tag_#{i}]]" }.join(" ")
        assert_equal(true, build(:dmail, body: valid_body).valid?)
        assert_equal(true, build(:dmail, from: User.system, body: "#{valid_body} topic #1").valid?)

        invalid_dmail = build(:dmail, body: "#{valid_body} topic #1").tap(&:validate)
        assert_includes(invalid_dmail.errors[:body], "can't include more than #{Dmail::MAX_LINKS} links")
      end

      should "not allow links longer than 2048 bytes, except in automated dmails" do
        body = "https://www.example.com/#{"a" * 3000}"
        dmail = build(:dmail, body: body).tap(&:validate)

        assert_equal(["can't include links longer than 2048 bytes"], dmail.errors[:body])
        assert_equal(true, build(:dmail, from: User.system, body: body).valid?)
      end

      should "not check the number of links when the body is too long" do
        dmail = build(:dmail, body: (1..6_000).map { |i| "[[tag_#{i}]]" }.join(" ")).tap(&:validate)
        assert_equal(["is too long (maximum is 50000 characters)"], dmail.errors[:body])
      end

      should "not allow NSFW media embeds" do
        post = create(:post, rating: "e")
        dmail = build(:dmail, body: "!post ##{post.id}").tap(&:validate)

        assert_includes(dmail.errors[:body], "can't include NSFW images")
      end

      should "not allow media assets that look NSFW" do
        asset = create(:media_asset)
        dmail = build(:dmail, body: "!asset ##{asset.id}")
        assert_equal(true, dmail.valid?)

        create(:ai_tag, media_asset: asset, tag: build(:tag, name: "rating:e").tap { it.save!(validate: false) }, score: 90)
        dmail = build(:dmail, body: "!asset ##{asset.id}").tap(&:validate)
        assert_equal(["can't include NSFW images"], dmail.errors[:body])
      end
    end
  end
end
