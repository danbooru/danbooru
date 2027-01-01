require "test_helper"

class UserTest < ActiveSupport::TestCase
  def assert_promoted_to(new_level, user, promoter)
    user.promote_to!(new_level, promoter)
    assert_equal(new_level, user.reload.level)
  end

  def assert_not_promoted_to(new_level, user, promoter)
    assert_raise(User::PrivilegeError) do
      user.promote_to!(new_level, promoter)
    end

    assert_not_equal(new_level, user.reload.level)
  end

  context "A user" do
    setup do
      @user = create(:user)
    end

    context "promoting a user" do
      setup do
        @builder = create(:builder_user)
        @mod = create(:moderator_user)
        @admin = create(:admin_user)
        @owner = create(:superadmin_user)
        @superadmin = create(:superadmin_user)
      end

      should "allow moderators to promote users up to approver level" do
        assert_promoted_to(User::Levels::GOLD, @user, @mod)
        assert_promoted_to(User::Levels::PLATINUM, @user, @mod)
        assert_promoted_to(User::Levels::BUILDER, @user, @mod)
        assert_promoted_to(User::Levels::CONTRIBUTOR, @user, @mod)
        assert_promoted_to(User::Levels::APPROVER, @user, @mod)

        assert_not_promoted_to(User::Levels::MODERATOR, @user, @mod)
        assert_not_promoted_to(User::Levels::ADMIN, @user, @mod)
        assert_not_promoted_to(User::Levels::SUPERADMIN, @user, @mod)
      end

      should "allow admins to promote users up to moderator level" do
        assert_promoted_to(User::Levels::GOLD, @user, @admin)
        assert_promoted_to(User::Levels::PLATINUM, @user, @admin)
        assert_promoted_to(User::Levels::BUILDER, @user, @admin)
        assert_promoted_to(User::Levels::CONTRIBUTOR, @user, @admin)
        assert_promoted_to(User::Levels::APPROVER, @user, @admin)
        assert_promoted_to(User::Levels::MODERATOR, @user, @admin)

        assert_not_promoted_to(User::Levels::ADMIN, @user, @admin)
        assert_not_promoted_to(User::Levels::SUPERADMIN, @user, @admin)
      end

      should "not allow anyone to promote or demote the system user" do
        assert_not_promoted_to(User::Levels::MEMBER, User.system, @owner)
        assert_not_promoted_to(User::Levels::ADMIN, User.system, @owner)
      end

      should "allow a superadmin to promote users up to admin level" do
        assert_promoted_to(User::Levels::GOLD, @user, @superadmin)
        assert_promoted_to(User::Levels::PLATINUM, @user, @superadmin)
        assert_promoted_to(User::Levels::BUILDER, @user, @superadmin)
        assert_promoted_to(User::Levels::MODERATOR, @user, @superadmin)
        assert_promoted_to(User::Levels::ADMIN, @user, @superadmin)

        assert_not_promoted_to(User::Levels::SUPERADMIN, @user, @superadmin)
      end

      should "not allow a superadmin to promote users to superadmin or demote superadmins" do
        assert_not_promoted_to(User::Levels::SUPERADMIN, @user, @owner)
        assert_not_promoted_to(User::Levels::ADMIN, @superadmin, @owner)
      end

      should "allow promoting users to superadmin and demoting superadmins when skipping validation" do
        UserPromotion.new(@user, User.system, User::Levels::SUPERADMIN).promote!(validate: false)
        assert_equal(User::Levels::SUPERADMIN, @user.reload.level)
        assert_equal(true, ModAction.user_level_change.exists?(subject: @user, description: %{promoted "#{@user.name}":/users/#{@user.id} from Member to Superadmin}))
        assert_equal(true, @user.feedback.exists?)

        UserPromotion.new(@user, User.system, User::Levels::MEMBER).promote!(validate: false)
        assert_equal(User::Levels::MEMBER, @user.reload.level)
        assert_equal(true, ModAction.user_level_change.exists?(subject: @user, description: %{demoted "#{@user.name}":/users/#{@user.id} from Superadmin to Member}))
      end

      should "not allow non-moderators to promote other users" do
        assert_not_promoted_to(User::Levels::GOLD, @user, @builder)
        assert_not_promoted_to(User::Levels::PLATINUM, @user, @builder)
        assert_not_promoted_to(User::Levels::BUILDER, @user, @builder)
        assert_not_promoted_to(User::Levels::MODERATOR, @user, @builder)
        assert_not_promoted_to(User::Levels::ADMIN, @user, @builder)
        assert_not_promoted_to(User::Levels::SUPERADMIN, @user, @builder)
      end

      should "not allow users to promote or demote other users at their rank or above" do
        assert_not_promoted_to(User::Levels::ADMIN, create(:moderator_user), @mod)
        assert_not_promoted_to(User::Levels::BUILDER, create(:moderator_user), @mod)

        assert_not_promoted_to(User::Levels::SUPERADMIN, create(:admin_user), @admin)
        assert_not_promoted_to(User::Levels::MODERATOR, create(:admin_user), @admin)

        assert_not_promoted_to(User::Levels::ADMIN, create(:superadmin_user), @superadmin)
      end

      should "not allow users to promote themselves" do
        assert_not_promoted_to(User::Levels::ADMIN, @mod, @mod)
        assert_not_promoted_to(User::Levels::SUPERADMIN, @admin, @admin)
      end

      should "not allow users to demote themselves" do
        assert_not_promoted_to(User::Levels::MEMBER, @mod, @mod)
        assert_not_promoted_to(User::Levels::MEMBER, @admin, @admin)
        assert_not_promoted_to(User::Levels::MEMBER, @superadmin, @superadmin)
        assert_not_promoted_to(User::Levels::MEMBER, @owner, @owner)
      end

      should "not allow users to be promoted to an invalid level" do
        assert_not_promoted_to(User::Levels::ANONYMOUS, @user, @mod)
        assert_not_promoted_to(-1, @user, @mod)
        assert_not_promoted_to(1, @user, @mod)
      end

      should "keep private favorites on when a Gold user is demoted" do
        user = create(:gold_user, enable_private_favorites: true)
        user.promote_to!(User::Levels::MEMBER, @mod)

        assert_equal(User::Levels::MEMBER, user.reload.level)
        assert_equal(true, user.enable_private_favorites)
      end

      should "create a neutral feedback" do
        @user.promote_to!(User::Levels::GOLD, @mod)
        assert_equal("You have been promoted to a Gold level account from Member.", @user.feedback.last.body)
      end

      should "send an automated dmail to the user" do
        bot = create(:user)
        User.stubs(:system).returns(bot)

        assert_difference("Dmail.count", 1) do
          @user.promote_to!(User::Levels::GOLD, @admin)
        end

        assert(@user.dmails.exists?(from: bot, to: @user, title: "Your account has been updated"))
        assert_not(@user.dmails.exists?(from: bot, to: @user, title: "Your user record has been updated"))
      end

      should "max out the user's upload points when promoting to contributor or higher" do
        assert_equal(UploadLimit::INITIAL_POINTS, @user.upload_points)

        @user.promote_to!(User::Levels::CONTRIBUTOR, @admin)
        assert_equal(UploadLimit::MAXIMUM_POINTS, @user.reload.upload_points)
      end

      should "recalculate the user's upload points when demoting them to below a contributor" do
        assert_equal(UploadLimit::MAXIMUM_POINTS, @mod.upload_points)

        @mod.promote_to!(User::Levels::MEMBER, @admin)
        assert_equal(UploadLimit::INITIAL_POINTS, @mod.reload.upload_points)
      end
    end

    should "authenticate password" do
      assert_equal(@user, @user.authenticate_password("password"))
      assert_equal(false, @user.authenticate_password("password2"))
    end

    should "check bcrypt even when authenticating a deleted user" do
      @user.update!(is_deleted: true)
      BCrypt::Password.any_instance.expects(:==).once.returns(true)
      assert_equal(false, @user.authenticate_password("password"))
    end

    should "not authenticate the system user" do
      Danbooru.config.stubs(:system_user).returns(@user.name)
      api_key = create(:api_key, user: @user)

      assert_equal(false, @user.authenticate_password("password"))
      assert_equal(false, @user.authenticate_api_key(api_key.key))
    end

    context "User.owner" do
      should "be the first superadmin" do
        owner = create(:superadmin_user)
        create(:superadmin_user)

        assert_equal(owner, User.owner)
      end
    end

    context "User.system" do
      should "find the system user by name, ignoring case" do
        Danbooru.config.stubs(:system_user).returns(@user.name.upcase)

        assert_equal(@user, User.system)
      end

      should "raise an error if the system user doesn't exist" do
        Danbooru.config.stubs(:system_user).returns("nonexistent_bot")

        assert_raises(ActiveRecord::RecordNotFound) { User.system }
      end
    end

    should "verify a dummy password against bcrypt and always return false" do
      BCrypt::Password.any_instance.expects(:==).once.returns(true)
      assert_equal(false, User.verify_dummy_password?(""))
    end

    context "password" do
      should "be at least 8 characters long for new users" do
        assert_equal(["Password is too short (minimum is 8 characters)"], build(:user, password: "1234567").tap(&:validate).errors.full_messages)
        assert_equal(true, build(:user, password: "12345678").valid?)
      end

      should "be at least 8 characters long when changed" do
        @user.password = "1234567"
        assert_equal(["Password is too short (minimum is 8 characters)"], @user.tap(&:validate).errors.full_messages)
      end

      should "not be blank when changed" do
        @user.password = "   "
        assert_equal(["Password is too short (minimum is 8 characters)"], @user.tap(&:validate).errors.full_messages)

        @user.password = nil
        assert_equal(["Password is too short (minimum is 8 characters)"], @user.tap(&:validate).errors.full_messages)
      end

      should "not have appeared in a data breach unless insecure passwords are allowed" do
        Danbooru.config.stubs(:pwned_passwords_enabled?).returns(true)

        user = build(:user, password: "password")
        assert_equal(["Password has appeared in a data breach on another site. Choose a password you haven't used anywhere else"], user.tap(&:validate).errors.full_messages)
        assert_equal(true, build(:user, password: "password", allow_insecure_password: true).valid?)
      end

      should "not be revalidated for existing users with short passwords" do
        @user.update_columns(bcrypt_password_hash: BCrypt::Password.create(@user.hash_password("12345"))) # rubocop:disable Rails/SkipsModelValidations
        @user.reload

        assert_equal(@user, @user.authenticate_password("12345"))
        assert_equal(true, @user.update(comment_threshold: -10))
      end
    end

    should "normalize its level" do
      user = create(:user, level: User::Levels::SUPERADMIN)
      assert_equal(true, user.is_superadmin?)
      assert_equal(true, user.is_moderator?)
      assert_equal(true, user.is_gold?)

      user = create(:user, level: User::Levels::ADMIN)
      assert_equal(false, user.is_superadmin?)
      assert_equal(true, user.is_moderator?)
      assert_equal(true, user.is_gold?)

      user = create(:user, level: User::Levels::MODERATOR)
      assert_equal(false, user.is_superadmin?)
      assert_equal(false, user.is_admin?)
      assert_equal(true, user.is_moderator?)
      assert_equal(true, user.is_gold?)

      user = create(:user, level: User::Levels::GOLD)
      assert_equal(false, user.is_superadmin?)
      assert_equal(false, user.is_admin?)
      assert_equal(false, user.is_moderator?)
      assert_equal(true, user.is_gold?)

      user = create(:user)
      assert_equal(false, user.is_superadmin?)
      assert_equal(false, user.is_admin?)
      assert_equal(false, user.is_moderator?)
      assert_equal(false, user.is_gold?)
    end

    context "#limit_2fa_attempts! method" do
      setup do
        Danbooru.config.stubs(:rate_limits_enabled?).returns(true)
        freeze_time
      end

      should "allow 10 attempts, then 1 per 10 minutes" do
        RateLimit.uncached do
          10.times { assert_nothing_raised { @user.limit_2fa_attempts! } }
          assert_raises(RateLimiter::RateLimitError) { @user.limit_2fa_attempts! }

          travel 5.minutes
          assert_raises(RateLimiter::RateLimitError) { @user.limit_2fa_attempts! }

          travel 16.minutes
          assert_nothing_raised { @user.limit_2fa_attempts! }
        end
      end

      should "limit each account separately" do
        RateLimit.uncached do
          10.times { @user.limit_2fa_attempts! }

          assert_raises(RateLimiter::RateLimitError) { @user.limit_2fa_attempts! }
          assert_nothing_raised { create(:user).limit_2fa_attempts! }
        end
      end
    end

    context "#verify_backup_code! method" do
      setup do
        @user = create(:user_with_2fa, backup_codes: [1111_1111, 2222_2222, 3333_3333])
      end

      should "accept a backup code and replace it with a new one" do
        assert_equal(true, @user.verify_backup_code!("11111111"))
        assert_equal(false, @user.reload.backup_codes.include?(1111_1111))
        assert_equal(3, @user.backup_codes.size)
      end

      should "reject an incorrect backup code" do
        assert_equal(false, @user.verify_backup_code!("99999999"))
        assert_equal([1111_1111, 2222_2222, 3333_3333], @user.reload.backup_codes)
      end

      should "reject a backup code that was used by a concurrent request" do
        User.find(@user.id).verify_backup_code!("11111111")

        assert_equal(false, @user.verify_backup_code!("11111111"))
      end
    end

    context "#verify_totp! method" do
      setup do
        @user = create(:user_with_2fa)
        freeze_time
      end

      should "accept a correct code" do
        assert_equal(true, @user.verify_totp!(@user.totp.code))
      end

      should "reject an incorrect code" do
        assert_equal(false, @user.verify_totp!("000000"))
      end

      should "reject a code that has already been used" do
        code = @user.totp.code

        assert_equal(true, @user.verify_totp!(code))
        assert_equal(false, @user.verify_totp!(code))
      end

      should "reject a code that was used by a concurrent request" do
        code = @user.totp.code
        User.find(@user.id).verify_totp!(code)

        assert_equal(false, @user.verify_totp!(code))
      end

      should "reject a code that is older than the last used code" do
        old_code = travel_to(30.seconds.ago) { @user.totp.code }

        assert_equal(true, @user.verify_totp!(@user.totp.code))
        assert_equal(false, @user.verify_totp!(old_code))
      end

      should "accept codes from a new secret after the secret is changed" do
        @user.verify_totp!(@user.totp.code)

        @user.update_totp_secret!(TOTP.generate_secret, request: stub(remote_ip: "1.1.1.1", user_agent: "Firefox", session: { session_id: "1234" }))
        assert_equal(true, @user.verify_totp!(@user.totp.code))
      end
    end

    context "#reset_password method" do
      setup do
        @user = create(:user_with_2fa, backup_codes: [1111_1111, 2222_2222, 3333_3333])
        @request = mock
        @request.stubs(:remote_ip).returns("1.1.1.1")
        @request.stubs(:user_agent).returns("Firefox")
        @request.stubs(:session).returns(session_id: "1234")
      end

      should "reject a backup code that was used by a concurrent request" do
        User.find(@user.id).verify_backup_code!("11111111")

        assert_equal(false, @user.reset_password(new_password: "newpassword", password_confirmation: "newpassword", verification_code: "11111111", request: @request))
        assert_equal(false, @user.reload.authenticate_password("newpassword"))
      end
    end

    context "#recently_verified_account?" do
      should "be true within 24 hours of an account_verification event" do
        create(:user_event, user: @user, category: :account_verification)

        assert_equal(true, @user.recently_verified_account?)
      end

      should "be false more than 24 hours after an account_verification event" do
        create(:user_event, user: @user, category: :account_verification, created_at: 25.hours.ago)

        assert_equal(false, @user.recently_verified_account?)
      end

      should "be false for a plain email_verification event that wasn't a promotion" do
        create(:user_event, user: @user, category: :email_verification)

        assert_equal(false, @user.recently_verified_account?)
      end

      should "be false for a user with no verification events" do
        assert_equal(false, @user.recently_verified_account?)
      end
    end

    context "searching for users by name" do
      setup do
        @miku = create(:user, name: "hatsune_miku")
      end

      should "be case-insensitive" do
        assert_equal("hatsune_miku", User.normalize_name("Hatsune_Miku"))
        assert_equal(@miku.id, User.find_by_name("Hatsune_Miku").id)
      end

      should "handle whitespace" do
        assert_equal("hatsune_miku", User.normalize_name(" hatsune miku "))
        assert_equal(@miku.id, User.find_by_name(" hatsune miku ").id)
      end

      should "return nil for nonexistent names" do
        assert_nil(User.find_by_name("does_not_exist"))
      end

      should "work for names containing asterisks or backslashes" do
        @user1 = build(:user, name: "user*1")
        @user2 = build(:user, name: "user\\2")
        @user3 = build(:user, name: "user\\*3")

        @user1.save(validate: false)
        @user2.save(validate: false)
        @user3.save(validate: false)

        assert_equal(@user1.id, User.find_by_name("user*1").id)
        assert_equal(@user2.id, User.find_by_name("user\\2").id)
        assert_equal(@user3.id, User.find_by_name("user\\*3").id)
      end
    end

    context "when serializing to JSON/XML" do
      should "not include private information in the JSON or XML representations" do
        @user = create(:user)

        as(@user) do
          assert_no_match(/addr/, @user.to_json)
          assert_no_match(/password/, @user.to_json)
          assert_no_match(/addr/, @user.to_xml)
          assert_no_match(/password/, @user.to_xml)
        end
      end
    end

    context "when searched by name" do
      should "match wildcards" do
        user1 = build(:user, name: "foo")
        user2 = build(:user, name: "foo*bar")
        user3 = build(:user, name: "bar\\*baz")

        user1.save(validate: false)
        user2.save(validate: false)
        user3.save(validate: false)

        assert_search_equals([user2, user1], name: "foo*")
        assert_search_equals(user2, name: "foo\\*bar")
        assert_search_equals(user3, name: "bar\\\\*baz")
      end
    end

    context "custom CSS" do
      should "raise a validation error on invalid custom CSS" do
        user = build(:user, custom_style: "}}}")

        assert_equal(true, user.invalid?)
        assert_match(/contains a syntax error/, user.errors[:custom_style].first)
      end

      should "allow blank CSS" do
        user = build(:user, custom_style: " ")

        assert_equal(true, user.valid?)
      end
    end

    context "during validation" do
      subject { build(:user) }

      context "of the name" do
        should "not contain whitespace" do
          # U+2007: https://en.wikipedia.org/wiki/Figure_space
          user = build(:user, name: "foo\u2007bar")
          user.save
          assert_equal(["Name can't contain whitespace"], user.errors.full_messages)
        end

        should "not conflict with an existing name" do
          create(:user, name: "bkub")
          user = build(:user, name: "BKUB")
          user.save
          assert_equal(["Name already taken"], user.errors.full_messages)
        end

        should "not conflict with a name another user recently changed away from" do
          user = create(:user, name: "bkub")
          create(:user_name_change_request, user: user, original_name: "bkub", desired_name: "bkub2")

          new_user = build(:user, name: "BKUB")
          new_user.save
          assert_equal(["Name was recently used by another user"], new_user.errors.full_messages)
        end

        should "be less than 25 characters long" do
          user = build(:user, name: "a" * 25)
          user.save
          assert_equal(["Name must be less than 25 characters long"], user.errors.full_messages)
        end

        should "not contain a colon" do
          user = build(:user, name: "a:b")
          user.save
          assert_equal(["Name can't contain ':'"], user.errors.full_messages)
        end

        should "not begin with an underscore" do
          user = build(:user, name: "_x")
          user.save
          assert_equal(["Name can't start with '_'"], user.errors.full_messages)
        end

        should "not end with an underscore" do
          user = build(:user, name: "x_")
          user.save
          assert_equal(["Name can't end with '_'"], user.errors.full_messages)
        end

        should "not contain consecutive underscores" do
          user = build(:user, name: "x__y")
          user.save
          assert_equal(["Name can't contain multiple underscores in a row"], user.errors.full_messages)
        end

        should "not allow non-ASCII characters" do
          user = build(:user, name: "Pokémon")
          user.save
          assert_equal(["Name must contain only basic letters or numbers"], user.errors.full_messages)
        end

        should "not allow Kangxi radicals that look like Han characters" do
          user = build(:user, name: "⼭田")
          user.save
          assert_equal(["Name must be written as '山田'"], user.errors.full_messages)
        end

        should "not allow halfwidth Katakana" do
          user = build(:user, name: "ﾊﾝｶｸ")
          user.save
          assert_equal(["Name must be written as 'ハンカク'"], user.errors.full_messages)
        end

        should "not make existing names with halfwidth Katakana invalid" do
          user = create(:user)
          user.update!(name: "ﾊﾝｶｸ")
          assert_equal(false, user.reload.name_invalid?)
        end

        should "not allow renaming to halfwidth Katakana" do
          user = create(:user)
          request = build(:user_name_change_request, user: user, original_name: user.name, desired_name: "ﾊﾝｶｸ")
          request.save
          assert_equal(["Desired name must be written as 'ハンカク'"], request.errors.full_messages)
        end

        should "not allow CJK compatibility ideographs" do
          user = build(:user, name: "豈a")
          user.save
          assert_equal(["Name must be written as '豈a'"], user.errors.full_messages)
        end

        should "allow normal Han, Hangul, Hiragana, and Katakana characters" do
          assert(create(:user, name: "山田").valid?)
          assert(create(:user, name: "한국어").valid?)
          assert(create(:user, name: "ひらがな").valid?)
          assert(create(:user, name: "ハンカク").valid?)
        end

        should "not allow names ending in file extensions" do
          user = build(:user, name: "evazion.json")
          user.save
          assert_equal(["Name can't end with a file extension"], user.errors.full_messages)
        end

        should "not allow the system user's name" do
          Danbooru.config.stubs(:system_user).returns("SystemBot")
          user = build(:user, name: "systembot")
          user.save
          assert_equal(["Name is a reserved name and can't be used"], user.errors.full_messages)
        end

        should "not ask the system user to change their name" do
          assert_equal(false, User.system.name_invalid?)
        end

        should "not be in the same format as a deleted user" do
          user = build(:user, name: "user_1234")
          user.save
          assert_equal(["Name can't be the same as a deleted user"], user.errors.full_messages)

          user = build(:user, name: "User_1234")
          user.save
          assert_equal(["Name can't be the same as a deleted user"], user.errors.full_messages)
        end

        should "not allow blacklisted names" do
          Danbooru.config.stubs(:user_name_blacklist).returns(["voldemort"])
          user = build(:user, name: "voldemort42")
          user.save
          assert_equal(["Name is not allowed"], user.errors.full_messages)
        end

        should_not allow_value("any").for(:name)
        should_not allow_value("none").for(:name)
        should_not allow_value("new").for(:name)
        should_not allow_value("admin").for(:name)
        should_not allow_value("mod").for(:name)
        should_not allow_value("moderator").for(:name)

        should allow_value("xy").for(:name)
        should_not allow_value("x").for(:name).with_message("must be more than 1 character long")

        should_not allow_value("foo_\u115F").for(:name)
        should_not allow_value("foo_\u1160").for(:name)
        should_not allow_value("foo_\u3164").for(:name)
        should_not allow_value("foo_\uFFA0").for(:name)
      end

      context "of level" do
        should allow_value(User::Levels::RESTRICTED).for(:level)
        should allow_value(User::Levels::MEMBER).for(:level)
        should allow_value(User::Levels::GOLD).for(:level)
        should allow_value(User::Levels::PLATINUM).for(:level)
        should allow_value(User::Levels::BUILDER).for(:level)
        should allow_value(User::Levels::CONTRIBUTOR).for(:level)
        should allow_value(User::Levels::APPROVER).for(:level)
        should allow_value(User::Levels::MODERATOR).for(:level)
        should allow_value(User::Levels::ADMIN).for(:level)
        should allow_value(User::Levels::SUPERADMIN).for(:level)

        should_not allow_value(User::Levels::ANONYMOUS).for(:level)
        should_not allow_value(-1).for(:level)
        should_not allow_value(1).for(:level)
      end

      context "of the time zone" do
        should allow_value("Pacific Time (US & Canada)").for(:time_zone)
        should allow_value("America/Chicago").for(:time_zone)

        should "reject unknown and blank time zones" do
          [nil, "", "Unknown Time Zone"].each do |time_zone|
            assert_equal(false, @user.update(time_zone: time_zone))
            assert_includes(@user.errors[:time_zone], "must be a recognized time zone. Choose one from the list.")
          end
        end

        should "reject time zones longer than 100 characters" do
          assert_equal(false, @user.update(time_zone: "x" * 101))
          assert_includes(@user.errors[:time_zone], "is too long (maximum is 100 characters)")
        end

        should "allow unrelated updates when the saved time zone is invalid" do
          @user.update_column(:time_zone, "Unknown Time Zone") # rubocop:disable Rails/SkipsModelValidations -- simulate a value saved before validation

          assert_equal(true, @user.update(per_page: 30))
        end
      end

      context "of posts per page" do
        should "default to the posts_per_page config option" do
          Danbooru.config.stubs(:posts_per_page).returns(50)

          assert_equal(50, User.new.per_page)
          assert_equal(50, User.anonymous.per_page)
        end

        should "clamp an out-of-range posts_per_page config option" do
          Danbooru.config.stubs(:posts_per_page).returns("500")
          assert_equal(PostSets::Post::MAX_PER_PAGE, User.new.per_page)

          Danbooru.config.stubs(:posts_per_page).returns("abc")
          assert_equal(1, User.new.per_page)
        end

        should allow_value(1).for(:per_page)
        should allow_value(200).for(:per_page)

        should_not allow_value(0).for(:per_page)
        should_not allow_value(201).for(:per_page)
        should_not allow_value("abc").for(:per_page).with_message("must be a whole number between 1 and 200")
        should_not allow_value("1abc").for(:per_page).with_message("must be a whole number between 1 and 200")
        should_not allow_value("1.9").for(:per_page).with_message("must be a whole number between 1 and 200")

        should "have a readable error message" do
          user = build(:user, per_page: 1000).tap(&:validate)
          assert_includes(user.errors.full_messages, "Posts per page must be a whole number between 1 and 200")
        end

        should "allow unrelated updates when the saved value is invalid" do
          @user.update_column(:per_page, 1000) # rubocop:disable Rails/SkipsModelValidations -- simulate a value saved before validation

          assert_equal(true, @user.update(comment_threshold: -10))
        end
      end

      context "of default image size" do
        should allow_value("large").for(:default_image_size)
        should allow_value("original").for(:default_image_size)

        should_not allow_value("medium").for(:default_image_size)
        should_not allow_value("").for(:default_image_size)

        should "allow unrelated updates when the saved value is invalid" do
          @user.update_column(:default_image_size, "medium") # rubocop:disable Rails/SkipsModelValidations -- simulate a value saved before validation

          assert_equal(true, @user.update(per_page: 30))
        end
      end

      context "of comment threshold" do
        should allow_value(-100).for(:comment_threshold)
        should allow_value(5).for(:comment_threshold)

        should_not allow_value(-101).for(:comment_threshold)
        should_not allow_value(6).for(:comment_threshold)
        should_not allow_value("abc").for(:comment_threshold).with_message("must be a whole number between -100 and 5")
        should_not allow_value("1abc").for(:comment_threshold).with_message("must be a whole number between -100 and 5")
        should_not allow_value("1.9").for(:comment_threshold).with_message("must be a whole number between -100 and 5")

        should "have a readable error message" do
          user = build(:user, comment_threshold: 6).tap(&:validate)
          assert_includes(user.errors.full_messages, "Comment threshold must be a whole number between -100 and 5")
        end

        should "allow unrelated updates when the saved value is invalid" do
          @user.update_column(:comment_threshold, 6) # rubocop:disable Rails/SkipsModelValidations -- simulate a value saved before validation

          assert_equal(true, @user.update(per_page: 30))
        end
      end

      context "of theme" do
        should allow_value("dark").for(:theme)
        should_not allow_value("bogus").for(:theme).with_message("is not included in the list")
      end

      context "of true/false settings" do
        should_not allow_values(nil, "no", "not").for(:receive_email_notifications).with_message("must be true or false")
        should_not allow_values(nil, "no", "not").for(:new_post_navigation_layout).with_message("must be true or false")
        should_not allow_values(nil, "no", "not").for(:enable_private_favorites).with_message("must be true or false")
        should_not allow_values(nil, "no", "not").for(:show_deleted_posts).with_message("must be true or false")
        should_not allow_values(nil, "no", "not").for(:show_deleted_children).with_message("must be true or false")
        should_not allow_values(nil, "no", "not").for(:disable_tagged_filenames).with_message("must be true or false")
        should_not allow_values(nil, "no", "not").for(:disable_mobile_gestures).with_message("must be true or false")
        should_not allow_values(nil, "no", "not").for(:enable_safe_mode).with_message("must be true or false")
        should_not allow_values(nil, "no", "not").for(:enable_desktop_mode).with_message("must be true or false")
        should_not allow_values(nil, "no", "not").for(:disable_post_tooltips).with_message("must be true or false")
        should_not allow_values(nil, "no", "not").for(:is_banned).with_message("must be true or false")
        should_not allow_values(nil, "no", "not").for(:requires_verification).with_message("must be true or false")
        should_not allow_values(nil, "no", "not").for(:is_verified).with_message("must be true or false")
      end

      context "of private favorites" do
        should "not allow enabling private favorites without a Gold account" do
          user = create(:user, enable_private_favorites: false)
          user.enable_private_favorites = true

          assert_equal(false, user.valid?)
          assert_equal(["Private favorites and votes require a Gold account"], user.errors.full_messages_for(:enable_private_favorites))
        end
      end

      context "of blacklisted tags" do
        should normalize_attribute(:blacklisted_tags).from(" foo\n bar \n baz ").to("foo\nbar\nbaz")
        should normalize_attribute(:blacklisted_tags).from(" \t\n ").to("")

        should allow_value("").for(:blacklisted_tags)
        should allow_value("x" * 100_000).for(:blacklisted_tags)
        should allow_value((["x"] * 5_000).join("\n")).for(:blacklisted_tags)
        should allow_value((["x"] * 5_000).join(" ")).for(:blacklisted_tags)

        should_not allow_value("x" * 100_001).for(:blacklisted_tags)
        should_not allow_value((["x"] * 5_001).join("\n")).for(:blacklisted_tags)
        should_not allow_value((["x"] * 5_001).join(" ")).for(:blacklisted_tags)
      end

      context "of favorite tags" do
        should normalize_attribute(:favorite_tags).from(" foo bar ").to("foo bar")
        should normalize_attribute(:favorite_tags).from(" \t\n ").to("")

        should allow_value("").for(:favorite_tags)
        should allow_value("x" * 10_000).for(:favorite_tags)
        should allow_value((["x"] * 1_000).join(" ")).for(:favorite_tags)

        should_not allow_value((["x"] * 1_001).join(" ")).for(:favorite_tags)
        should_not allow_value("x" * 10_001).for(:favorite_tags)
      end

      context "of custom style" do
        should normalize_attribute(:custom_style).from(" foo bar ").to("foo bar")
        should normalize_attribute(:custom_style).from(" \t\n ").to("")

        should allow_value("").for(:custom_style)
        should allow_value("p { color: blue; }").for(:custom_style)
        should allow_value(".#{"x" * 39_900} { color: blue; }").for(:custom_style)

        should_not allow_value(".#{"x" * 40_001} { color: blue; }").for(:custom_style)
      end
    end

    context "#sockpuppet_accounts method" do
      should "return at most `limit` accounts" do
        user = create(:user)
        mod = create(:moderator_user)
        event = create(:user_event, user: user, category: :login, ip_addr: "1.2.3.4")
        create(:ip_geolocation, ip_addr: "1.2.3.4", is_proxy: false)
        create_list(:user, 3).each { |other| create(:user_event, user: other, category: :login, session_id: event.session_id, ip_addr: "1.2.3.5") }

        accounts = user.sockpuppet_accounts(mod, limit: 2)

        assert_equal(2, accounts[:session_ids][event.session_id].size)
      end

      should "not match other users on nil session IDs" do
        user = create(:user)
        other = create(:user)
        mod = create(:moderator_user)
        create(:user_event, user: user, category: :login, session_id: nil, login_session: nil, ip_addr: "1.2.3.4")
        create(:user_event, user: other, category: :login, session_id: nil, login_session: nil, ip_addr: "5.6.7.8")

        accounts = user.sockpuppet_accounts(mod)

        assert_empty(accounts[:session_ids])
        assert_empty(accounts[:ip_addresses])
      end

      should "find accounts sharing a non-proxy IP subnet and ignore proxy IPs" do
        user = create(:user)
        other = create(:user)
        proxy_other = create(:user)
        mod = create(:moderator_user)

        create(:ip_geolocation, ip_addr: "1.2.3.4", is_proxy: false)
        create(:ip_geolocation, ip_addr: "5.6.7.8", is_proxy: true)
        create(:user_event, user: user, category: :login, ip_addr: "1.2.3.4")
        create(:user_event, user: user, category: :login, ip_addr: "5.6.7.8")
        create(:user_event, user: other, category: :login, ip_addr: "1.2.3.99")
        create(:user_event, user: proxy_other, category: :login, ip_addr: "5.6.7.99")

        accounts = user.sockpuppet_accounts(mod)

        assert_equal([other], accounts[:ip_addresses][Danbooru::IpAddress.new("1.2.3.0/24")])
        assert_nil(accounts[:ip_addresses][Danbooru::IpAddress.new("5.6.7.0/24")])
      end

      should "only list an account that shares both a session and an IP under the session" do
        user = create(:user)
        other = create(:user)
        mod = create(:moderator_user)
        create(:ip_geolocation, ip_addr: "1.2.3.4", is_proxy: false)
        event = create(:user_event, user: user, category: :login, ip_addr: "1.2.3.4")
        create(:user_event, user: other, category: :login, session_id: event.session_id, ip_addr: "1.2.3.5")
        create(:user_event, user: other, category: :login, ip_addr: "1.2.3.6")

        accounts = user.sockpuppet_accounts(mod)

        assert_equal({ event.session_id => [other] }, accounts[:session_ids])
        assert_empty(accounts[:ip_addresses])
      end

      should "return the location of a subnet when only some of its IPs have a known location" do
        user = create(:user)
        mod = create(:moderator_user)
        geolocation = create(:ip_geolocation, ip_addr: "1.2.3.4", is_proxy: false, city: "Paris", country: "FR")
        create(:ip_geolocation, ip_addr: "1.2.3.3", is_proxy: false, city: nil, country: "FR")
        create(:user_event, user: user, category: :login, ip_addr: "1.2.3.4")
        create(:user_event, user: create(:user), category: :login, ip_addr: "1.2.3.3")
        create(:user_event, user: create(:user), category: :login, ip_addr: "1.2.3.4")
        create(:user_event, user: create(:user), category: :login, ip_addr: "1.2.3.5")

        accounts = user.sockpuppet_accounts(mod)

        assert_equal(geolocation, accounts[:ip_geolocations][Danbooru::IpAddress.new("1.2.3.0/24")])
      end
    end

    context "#has_forum_been_updated?" do
      should "not count updates to ignored topics" do
        user = create(:gold_user, last_forum_read_at: 1.day.ago)
        topic = create(:forum_topic)
        create(:forum_topic_visit, user: user, forum_topic: topic, last_read_at: 2.days.ago, status: :ignored)

        assert_equal(false, user.has_forum_been_updated?)
      end

      should "count every topic for Gold users who have never read the forum" do
        user = create(:gold_user, last_forum_read_at: nil)
        assert_equal(false, user.has_forum_been_updated?)

        create(:forum_topic, updated_at: 1.year.ago)
        assert_equal(true, user.has_forum_been_updated?)
      end

      should "always be false for users below Gold" do
        create(:forum_topic)

        assert_equal(false, create(:user, last_forum_read_at: nil).has_forum_been_updated?)
      end

      should "count old topics marked as unread" do
        user = create(:gold_user, last_forum_read_at: 1.day.ago)
        topic = create(:forum_topic, updated_at: 2.days.ago)
        create(:forum_topic_visit, user: user, forum_topic: topic, last_read_at: topic.updated_at, status: :unread)

        assert_equal(true, user.has_forum_been_updated?)
      end
    end
  end
end
