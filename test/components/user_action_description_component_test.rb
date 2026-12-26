require "test_helper"

class UserActionDescriptionComponentTest < ViewComponent::TestCase
  def render_action(model, current_user: @mod, **attributes)
    user_action = UserAction.for_user(current_user).find_by!(model: model, **attributes)

    as(current_user) do
      render_inline(UserActionDescriptionComponent.new(user_action: user_action, current_user: current_user))
    end
  end

  def assert_description(text)
    assert_equal(text, page.text.squish)
  end

  context "The UserActionDescriptionComponent" do
    setup do
      @mod = create(:moderator_user)
      @user = create(:user, name: "bkub")
      @other_user = create(:user, name: "mira")
      @post = create(:post, uploader: @user)
    end

    should "describe account creations, posts, and uploads" do
      render_action(@user)
      assert_description("bkub created their account.")

      render_action(@post)
      assert_description("bkub created post ##{@post.id}.")
      assert_css("a[data-user-id='#{@user.id}']")
      assert_css("a[href='/posts/#{@post.id}']")

      upload = create(:upload, uploader: @user)
      render_action(upload, current_user: @user)
      assert_description("bkub created upload ##{upload.id}.")
    end

    should "describe edits" do
      as(@user) do
        @artist = create(:artist, name: "some_artist")
        @commentary = create(:artist_commentary, post: @post)
        @note = create(:note, post: @post)
        @wiki_page = create(:wiki_page, title: "some_wiki")
      end

      render_action(@artist.versions.last)
      assert_description("bkub updated the artist some artist.")

      render_action(@commentary.versions.last)
      assert_description("bkub updated the commentary for post ##{@post.id}.")

      render_action(@note.versions.last)
      assert_description("bkub updated a note on post ##{@post.id}.")

      render_action(@wiki_page.versions.last)
      assert_description("bkub updated the some_wiki wiki.")
    end

    should "describe tag edits" do
      tag = create(:tag, name: "some_tag")
      tag.update!(category: Tag.categories.artist, updater: @user)
      render_action(tag.versions.last)

      assert_description("bkub updated the tag some_tag.")
    end

    should "describe tag aliases and implications" do
      render_action(create(:tag_alias, creator: @user, antecedent_name: "aaa", consequent_name: "bbb"))
      assert_description("bkub aliased aaa to bbb.")

      render_action(create(:tag_implication, creator: @user, antecedent_name: "ccc", consequent_name: "ddd"))
      assert_description("bkub implied ccc to ddd.")
    end

    should "describe bans" do
      banner = create(:admin_user, name: "banner")

      render_action(create(:ban, user: @user, banner: banner, duration: 1.week, reason: "bad [b]tags[/b]."))
      assert_description("bkub was banned for 7 days by banner (bad tags).")
      assert_css(".prose strong", text: "tags")

      render_action(create(:ban, user: @other_user, banner: banner, duration: Ban::FOREVER, reason: "spam"))
      assert_description("mira was banned forever by banner (spam).")
    end

    should "describe BURs" do
      topic = create(:forum_topic, title: "Some topic.")
      forum_post = create(:forum_post, topic: topic)

      render_action(create(:bulk_update_request, user: @user, forum_topic: topic, forum_post: forum_post))
      assert_description("bkub created a new BUR in Some topic.")

      bur = create(:bulk_update_request, user: @user)
      bur.update!(forum_topic: topic, forum_post: nil)
      render_action(bur)
      assert_description("bkub created a new BUR in Some topic.")
      assert_css("a[href='/forum_topics/#{topic.id}']")

      bur.update!(forum_topic: nil)
      render_action(bur)
      assert_description("bkub created a new BUR.")
    end

    should "describe forum topics, posts, and votes" do
      topic = create(:forum_topic, creator: @user, title: "Some topic.")
      forum_post = create(:forum_post, creator: @user, topic: topic)

      render_action(topic)
      assert_description('bkub created topic "Some topic.".')

      render_action(forum_post)
      assert_description("bkub posted in topic Some topic.")

      vote = create(:forum_post_vote, creator: @other_user, forum_post: forum_post, score: 1)
      render_action(vote)
      assert_description("mira upvoted a post in topic Some topic.")

      create(:bulk_update_request, forum_topic: topic, forum_post: forum_post)
      render_action(vote)
      assert_description("mira upvoted a BUR in topic Some topic.")
    end

    should "describe comments and comment votes" do
      comment = create(:comment, creator: @user, post: @post)

      render_action(comment)
      assert_description("bkub commented on post ##{@post.id}.")

      render_action(create(:comment_vote, user: @mod, comment: comment, score: -1))
      assert_description("#{@mod.name} downvoted a comment by bkub on post ##{@post.id}.")
    end

    should "describe dmails, favgroups, and saved searches" do
      dmail = create(:dmail, owner: @user, from: @user, to: @other_user, title: "hello")
      render_action(dmail, current_user: @user)
      assert_description("bkub sent a dmail to mira (hello).")

      render_action(create(:favorite_group, creator: @user, name: "some_group"))
      assert_description("bkub created public favgroup some group.")

      favgroup = create(:private_favorite_group, name: "secret_group")
      render_action(favgroup, current_user: favgroup.creator)
      assert_description("#{favgroup.creator.name} created private favgroup secret group.")

      render_action(create(:saved_search, user: @user, query: "touhou solo"), current_user: @user)
      assert_description("bkub saved search touhou solo.")
    end

    should "describe post appeals, approvals, replacements, and votes" do
      appeal = create(:post_appeal, creator: @user)
      render_action(appeal)
      assert_description("bkub appealed post ##{appeal.post_id}.")

      approval = create(:post_approval, user: @mod)
      render_action(approval)
      assert_description("#{@mod.name} approved post ##{approval.post_id}.")

      replacement = create(:post_replacement, creator: @mod, post: @post)
      replacement.update!(replacement_url: "https://www.example.com/1.jpg")
      render_action(replacement)
      assert_description("#{@mod.name} replaced post ##{@post.id} with https://www.example.com/1.jpg.")

      replacement.update!(replacement_url: "https://i.pximg.net/img-original/img/2014/10/03/18/10/20/46324488_p0.png")
      render_action(replacement)
      assert_description("#{@mod.name} replaced post ##{@post.id} with https://www.pixiv.net/artworks/46324488.")

      render_action(create(:post_vote, user: @mod, post: @post, score: 1))
      assert_description("#{@mod.name} upvoted post ##{@post.id}.")
    end

    should "describe flags" do
      flag = create(:post_flag, creator: @user, reason: "bad anatomy.")
      render_action(flag)

      assert_description("bkub flagged post ##{flag.post_id} (bad anatomy).")
    end

    should "describe disapprovals" do
      disapproval = create(:post_disapproval, user: create(:approver, name: "disapprover"), reason: "poor_quality", message: "blurry & <dark>")
      render_action(disapproval)
      assert_description("disapprover disapproved post ##{disapproval.post_id} (poor quality: blurry & <dark>).")

      disapproval.update!(reason: "breaks_rules", message: "")
      render_action(disapproval)
      assert_description("disapprover disapproved post ##{disapproval.post_id} (breaks rules).")
    end

    should "hide the disapprover from users who can't see it" do
      disapproval = create(:post_disapproval, reason: "breaks_rules", message: "")
      render_action(disapproval, current_user: @user)

      assert_description("hidden disapproved post ##{disapproval.post_id} (breaks rules).")
    end

    should "describe mod actions and moderation reports" do
      render_action(create(:mod_action, creator: @mod, description: "undeleted post ##{@post.id}"))
      assert_description("#{@mod.name} undeleted post ##{@post.id}.")

      report = create(:moderation_report, creator: @other_user, model: create(:forum_post, creator: @user), reason: "spam.")
      render_action(report)
      assert_description("mira reported a forum post by bkub (spam).")
    end

    should "describe feedback from both sides" do
      feedback = create(:user_feedback, creator: create(:builder_user, name: "miku"), user: @user, category: "negative")

      render_action(feedback, event_type: "create")
      assert_description("miku created a negative feedback for bkub.")

      render_action(feedback, event_type: "subject")
      assert_description("bkub received a negative feedback from miku.")
    end

    should "describe user events and name changes" do
      render_action(create(:user_event, user: @mod, category: :password_change))
      assert_description("#{@mod.name} changed their password.")

      render_action(create(:user_name_change_request, user: @user, original_name: "old_name", desired_name: "new_name"))
      assert_text("changed their name from old_name to new_name.", normalize_ws: true)
    end

    should "describe account upgrades" do
      render_action(create(:self_gold_upgrade, recipient: @user, status: "complete"), current_user: @user)
      assert_description("bkub upgraded to Gold.")

      render_action(create(:gift_gold_upgrade, purchaser: @user, recipient: @other_user, status: "refunded"), current_user: @user)
      assert_description("bkub upgraded mira to Gold (refunded).")
    end
  end
end
