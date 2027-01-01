require "test_helper"

class UserUpgradesControllerTest < ActionDispatch::IntegrationTest
  context "The user upgrades controller" do
    setup do
      Danbooru.config.stubs(:user_upgrades_enabled?).returns(true)
    end

    context "new action" do
      should "not show the upgrade account notice on the upgrade page" do
        Danbooru.config.stubs(:user_upgrades_enabled?).returns(true)
        @user = create(:user)

        get_auth posts_path, @user
        assert_select "#upgrade-account-notice"

        get_auth new_user_upgrade_path, @user
        assert_response :success
        assert_select "#upgrade-account-notice", count: 0
      end

      should "render for a self upgrade to Gold" do
        @user = create(:user)
        get_auth new_user_upgrade_path, @user

        assert_response :success
        assert_select "h1", text: "Upgrade Account"
        assert_select "form[action*='upgrade_type=gold'] button", text: "Upgrade to Gold"
      end

      should "render for a self upgrade to Platinum" do
        @user = create(:gold_user)
        get_auth new_user_upgrade_path, @user

        assert_response :success
        assert_select "form[action*='upgrade_type=gold']", count: 0
      end

      should "render for a gifted upgrade to Gold" do
        @recipient = create(:user)
        get_auth new_user_upgrade_path(user_id: @recipient.id), create(:user)

        assert_response :success
        assert_select "h1", text: "Gift Account Upgrade"
        assert_select "h6", text: "You are gifting this upgrade to #{@recipient.pretty_name}."
        assert_select "form[action*='user_id=#{@recipient.id}'] button", text: "Upgrade to Gold"
      end

      should "render for a gifted upgrade to Platinum" do
        @recipient = create(:gold_user)
        get_auth new_user_upgrade_path(user_id: @recipient.id), create(:user)

        assert_response :success
        assert_select "#a-new p", text: "#{@recipient.pretty_name} is already Gold and can't be upgraded!"
        assert_select "form[action*='upgrade_type=gold']", count: 0
      end

      should "render for an invalid gifted upgrade to a user who is already Platinum" do
        @recipient = create(:platinum_user)
        get_auth new_user_upgrade_path(user_id: @recipient.id), create(:user)

        assert_response :success
        assert_select "#a-new p", text: "#{@recipient.pretty_name} is already above Gold and can't be upgraded!"
        assert_select "form[action*='upgrade_type=gold']", count: 0
      end

      should "pass the country param on to the checkout" do
        get_auth new_user_upgrade_path(country: "DE"), create(:user)

        assert_response :success
        assert_select "form[action*='country=DE'] button", text: "Upgrade to Gold"
      end

      should "pass the promo param on to the checkout" do
        get_auth new_user_upgrade_path(promo: "true"), create(:user)

        assert_response :success
        assert_select "form[action*='promo=true'] button", text: "Upgrade to Gold"
      end

      should "render for an anonymous user" do
        get new_user_upgrade_path

        assert_response :success
        assert_select "a[href='#{new_user_path(url: new_user_upgrade_path)}']", text: "Create free account"
        assert_select "form[action*='upgrade_type=gold']", count: 0
      end

      should "redirect from the old links" do
        get "/user_upgrades/new"
        assert_redirected_to new_user_upgrade_path

        get "/user_upgrade/new"
        assert_redirected_to new_user_upgrade_path
      end

      should "return 400 for a user_id param that is an array or hash" do
        get new_user_upgrade_path(user_id: [create(:user).id])
        assert_response 400

        get new_user_upgrade_path(user_id: { a: create(:user).id })
        assert_response 400
      end
    end

    context "index action" do
      setup do
        @self_upgrade = create(:self_gold_upgrade)
        @gift_upgrade = create(:gift_gold_upgrade)
      end

      should "return 422 for true/false params that aren't true or false" do
        get_auth user_upgrades_path, create(:user), params: { search: { is_gifted: "abc" }}, as: :json
        assert_response 422
        assert_equal("is_gifted must be true or false", response.parsed_body["message"])
      end

      should "show the purchaser's upgrades to the purchaser" do
        get_auth user_upgrades_path, @gift_upgrade.purchaser

        assert_response :success
        assert_select "#user-upgrade-#{@gift_upgrade.id}", count: 1
      end

      should "show the recipient's upgrades to the recipient" do
        get_auth user_upgrades_path, @gift_upgrade.recipient

        assert_response :success
        assert_select "#user-upgrade-#{@gift_upgrade.id}", count: 1
      end

      should "not show upgrades to unrelated users" do
        get_auth user_upgrades_path, create(:user)

        assert_response :success
        assert_select "#user-upgrade-#{@gift_upgrade.id}", count: 0
      end

      should "not show upgrades to logged-out users" do
        get user_upgrades_path, as: :json
        assert_response :success
        assert_equal([], response.parsed_body)

        get user_upgrade_path(@gift_upgrade), as: :json
        assert_response 403
      end

      should "not show other users' upgrades to superadmins" do
        get_auth user_upgrades_path, create(:superadmin_user)

        assert_response :success
        assert_select "#user-upgrade-#{@self_upgrade.id}", count: 0
        assert_select "#user-upgrade-#{@gift_upgrade.id}", count: 0
      end

      should "search for gifted and self upgrades" do
        user = @self_upgrade.recipient
        @gift_upgrade.update!(purchaser: user)

        get_auth user_upgrades_path(search: { is_gifted: true }), user, as: :json
        assert_equal([@gift_upgrade.id], response.parsed_body.pluck("id"))

        get_auth user_upgrades_path(search: { is_gifted: false }), user, as: :json
        assert_equal([@self_upgrade.id], response.parsed_body.pluck("id"))
      end

      should "not show other users' upgrades to superadmins in the API" do
        get_auth user_upgrades_path(format: :json), create(:superadmin_user)

        assert_response :success
        assert_equal([], response.parsed_body)
      end
    end

    context "show action" do
      context "for a completed upgrade" do
        should "render for a self upgrade" do
          @user_upgrade = create(:self_gold_upgrade, status: "complete")
          get_auth user_upgrade_path(@user_upgrade), @user_upgrade.purchaser

          assert_response :success
          assert_select "#a-show p", text: /You are now a Gold user/
        end

        should "render for a gift upgrade for the purchaser" do
          @user_upgrade = create(:gift_gold_upgrade, status: "complete")
          get_auth user_upgrade_path(@user_upgrade), @user_upgrade.purchaser

          assert_response :success
          assert_select "#a-show p", text: /#{@user_upgrade.recipient.pretty_name} is now a Gold user/
        end

        should "render for a gift upgrade for the recipient" do
          @user_upgrade = create(:gift_gold_upgrade, status: "complete")
          get_auth user_upgrade_path(@user_upgrade), @user_upgrade.recipient

          assert_response :success
          assert_select "#a-show p", text: /#{@user_upgrade.purchaser.pretty_name} has upgraded your account to Gold/
        end

        should "be inaccessible to superadmins" do
          @user_upgrade = create(:self_gold_upgrade, status: "complete")
          get_auth user_upgrade_path(@user_upgrade), create(:superadmin_user)

          assert_response 403
        end

        should "be inaccessible to other users" do
          @user_upgrade = create(:self_gold_upgrade, status: "complete")
          get_auth user_upgrade_path(@user_upgrade), create(:user)

          assert_response 403
        end
      end

      context "for a refunded upgrade" do
        should "render" do
          @user_upgrade = create(:self_gold_upgrade, status: "refunded")
          get_auth user_upgrade_path(@user_upgrade), @user_upgrade.purchaser

          assert_response :success
          assert_select "#a-show p", text: /This purchase has been refunded/
        end
      end

      context "for a pending upgrade" do
        should "render" do
          @user_upgrade = create(:self_gold_upgrade, status: "pending")
          get_auth user_upgrade_path(@user_upgrade), @user_upgrade.purchaser

          assert_response :success
          assert_select "#a-show p", text: /This order is still being processed/
        end
      end
    end

    context "receipt action" do
      setup do
        @user_upgrade = create(:gift_gold_upgrade, status: "complete")
      end

      should "not allow unauthorized users to view the receipt" do
        get_auth receipt_user_upgrade_path(@user_upgrade), create(:user)

        assert_response 403
      end

      should "not allow the recipient to view the receipt" do
        get_auth receipt_user_upgrade_path(@user_upgrade), @user_upgrade.recipient

        assert_response 403
      end

      should "not allow the purchaser to view a pending receipt" do
        @user_upgrade.update!(status: "pending")
        get_auth receipt_user_upgrade_path(@user_upgrade), @user_upgrade.purchaser

        assert_response 403
      end

      # XXX not supported yet by stripe-ruby-mock
      should_eventually "allow the purchaser to view the receipt" do
        get_auth receipt_user_upgrade_path(@user_upgrade), @user_upgrade.purchaser

        assert_redirected_to "xxx"
      end

      should "not allow superadmins to view the receipt" do
        get_auth receipt_user_upgrade_path(@user_upgrade), create(:superadmin_user)

        assert_response 403
      end
    end

    context "payment action" do
      setup do
        @user_upgrade = create(:gift_gold_upgrade, status: "complete")
      end

      should "not allow unauthorized users to view the receipt" do
        get_auth payment_user_upgrade_path(@user_upgrade), @user_upgrade.purchaser

        assert_response 403
      end

      should "not allow superadmins to view the payment" do
        get_auth payment_user_upgrade_path(@user_upgrade), create(:superadmin_user)

        assert_response 403
      end
    end

    context "refund action" do
      should "not allow superadmins to create a refund" do
        @user_upgrade = create(:self_gold_upgrade, recipient: create(:gold_user), status: "complete")

        put_auth refund_user_upgrade_path(@user_upgrade), create(:superadmin_user), xhr: true

        assert_response 403
        assert_equal("complete", @user_upgrade.reload.status)
        assert_equal(User::Levels::GOLD, @user_upgrade.recipient.level)
      end

      should "not allow unauthorized users to create a refund" do
        @user_upgrade = create(:self_gold_upgrade, recipient: create(:gold_user), status: "complete")

        put_auth refund_user_upgrade_path(@user_upgrade), @user_upgrade.purchaser, xhr: true

        assert_response 403
        assert_equal("complete", @user_upgrade.reload.status)
        assert_equal(User::Levels::GOLD, @user_upgrade.recipient.level)
      end
    end
  end

  context "The user upgrades controller new action" do
    should "disable the purchase button when upgrades can't be purchased" do
      Danbooru.config.stubs(:user_upgrades_enabled?).returns(true)
      get_auth new_user_upgrade_path, create(:member_user)

      assert_response :success
      assert_select "form[action^='/user_upgrades'] button[disabled]", text: "Upgrade to Gold"
      assert_select "form[action^='/user_upgrades'] button:not([disabled])", count: 0
      assert_select "a[href='#{redeem_upgrade_codes_path}']"
    end

    should "say that upgrades are disabled when upgrading your own account" do
      get_auth new_user_upgrade_path, create(:user)

      assert_response :success
      assert_select "#a-new", text: /Gold upgrades are temporarily disabled/
    end
  end

  context "The user upgrades controller create action" do
    setup do
      @user = create(:member_user)
    end

    should "not allow anonymous users to create an upgrade" do
      assert_no_difference("UserUpgrade.count") do
        post user_upgrades_path(format: :json), params: { upgrade_type: "gold", payment_processor: "stripe" }
        assert_response 403
      end
    end

    should "not allow anonymous users to create a gifted upgrade" do
      assert_no_difference("UserUpgrade.count") do
        post user_upgrades_path(format: :json), params: { user_id: @user.id, upgrade_type: "gold", payment_processor: "stripe" }
        assert_response 403
      end
    end

    should "not allow members to create an upgrade" do
      assert_no_difference("UserUpgrade.count") do
        post_auth user_upgrades_path(format: :json), @user, params: { upgrade_type: "gold", payment_processor: "stripe" }
        assert_response 403
      end
    end

    should "not allow members to create a gifted upgrade" do
      assert_no_difference("UserUpgrade.count") do
        post_auth user_upgrades_path(format: :json), create(:member_user), params: { user_id: @user.id, upgrade_type: "gold", payment_processor: "stripe" }
        assert_response 403
      end
    end

    should "not allow Gold users to create an upgrade" do
      assert_no_difference("UserUpgrade.count") do
        post_auth user_upgrades_path(format: :json), create(:gold_user), params: { upgrade_type: "gold_to_platinum", payment_processor: "stripe" }
        assert_response 403
      end
    end

    should "not allow admins to create an upgrade" do
      assert_no_difference("UserUpgrade.count") do
        post_auth user_upgrades_path(format: :json), create(:admin_user), params: { user_id: @user.id, upgrade_type: "gold", payment_processor: "stripe" }
        assert_response 403
      end
    end

    should "not allow superadmins to create an upgrade" do
      assert_no_difference("UserUpgrade.count") do
        post_auth user_upgrades_path(format: :json), create(:superadmin_user), params: { user_id: @user.id, upgrade_type: "gold", payment_processor: "stripe" }
        assert_response 403
      end
    end
  end
end
