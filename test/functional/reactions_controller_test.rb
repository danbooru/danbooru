require "test_helper"

class ReactionsControllerTest < ActionDispatch::IntegrationTest
  context "The reactions controller" do
    setup do
      @user = create(:user)
      @public_post = create(:forum_post)
      @hidden_post = create(:forum_post, topic: create(:mod_up_forum_topic))

      # Reactions are disabled by default, so skip the reaction_id validation.
      @public_reaction = Reaction.new(creator: @user, model: @public_post, reaction_id: "like").tap { it.save!(validate: false) }
      @hidden_reaction = Reaction.new(creator: @user, model: @hidden_post, reaction_id: "like").tap { it.save!(validate: false) }
    end

    context "index action" do
      should "not show reactions on forum posts the user can't see" do
        get_auth reactions_path(only: "id,model[body]"), @user, as: :json

        assert_response :success
        assert_equal([@public_reaction.id], response.parsed_body.pluck("id"))
      end

      should "show reactions on hidden forum posts to users who can see them" do
        get_auth reactions_path(only: "id,model[body]"), create(:moderator_user), as: :json

        assert_response :success
        assert_equal([@hidden_reaction.id, @public_reaction.id], response.parsed_body.pluck("id"))
        assert_equal(@hidden_post.body, response.parsed_body.first.dig("model", "body"))
      end

      should "show reactions on a comment with the same ID as a hidden forum post" do
        comment = create(:comment, id: @hidden_post.id)
        comment_reaction = Reaction.new(creator: @user, model: comment, reaction_id: "like").tap { it.save!(validate: false) }

        get_auth reactions_path, @user, as: :json
        assert_response :success
        assert_equal([comment_reaction.id, @public_reaction.id], response.parsed_body.pluck("id"))
      end

      should "not show the text or author of deleted comments" do
        comment = create(:comment, is_deleted: true)
        Reaction.new(creator: @user, model: comment, reaction_id: "like").save!(validate: false)

        get reactions_path(search: { model_type: "Comment" }, only: "id,model", format: :json)
        assert_response :success
        assert_equal(comment.id, response.parsed_body.sole.dig("model", "id"))
        assert_not_includes(response.parsed_body.sole["model"].keys, "body")
        assert_not_includes(response.parsed_body.sole["model"].keys, "creator_id")

        get_auth reactions_path(search: { model_type: "Comment" }, only: "id,model", format: :json), create(:moderator_user)
        assert_equal(comment.body, response.parsed_body.sole.dig("model", "body"))
      end

      should "return no results when searching two types of model" do
        get_auth reactions_path(search: { Comment: { id: 1 }, ForumPost: { id: @public_post.id }}), @user, as: :json

        assert_response :success
        assert_equal([], response.parsed_body)
      end

      should "return no results when the model search doesn't match the model type" do
        get_auth reactions_path(search: { model_type: "Comment", ForumPost: { id: @public_post.id }}), @user, as: :json

        assert_response :success
        assert_equal([], response.parsed_body)
      end
    end

    context "show action" do
      should "not show reactions on forum posts the user can't see" do
        get_auth reaction_path(@hidden_reaction, only: "id,model[body]"), @user, as: :json

        assert_response 404
      end

      should "show reactions on forum posts the user can see" do
        get_auth reaction_path(@public_reaction, only: "id,model[body]"), @user, as: :json

        assert_response :success
        assert_equal(@public_post.body, response.parsed_body.dig("model", "body"))
      end
    end

    context "create action" do
      should "not allow anyone to react" do
        assert_no_difference("Reaction.count") do
          post_auth reactions_path, create(:admin_user), params: { reaction: { model_id: @public_post.id, model_type: "ForumPost", reaction_id: "like" }}
        end

        assert_response 403
      end
    end

    context "destroy action" do
      should "not allow anyone to delete reactions, even their own" do
        delete_auth reaction_path(@public_reaction), @user

        assert_response 403
        assert_equal(true, Reaction.exists?(@public_reaction.id))
      end
    end
  end
end
