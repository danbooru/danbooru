require "test_helper"

class AITagsControllerTest < ActionDispatch::IntegrationTest
  context "The AI tags controller" do
    context "index action" do
      setup do
        @tag1 = create(:tag, name: "solo")
        @tag2 = build(:tag, name: "rating:g").save!(validate: false)

        @posted_asset1 = create(:media_asset)
        @posted_asset2 = create(:media_asset)
        @unposted_asset1 = create(:media_asset)
        @unposted_asset2 = create(:media_asset)

        @post1 = create(:post, media_asset: @posted_asset1, tag_string: "solo", rating: "e")
        @post2 = create(:post, media_asset: @posted_asset2, tag_string: "tagme", rating: "g")

        @user = create(:user)

        MediaAsset.all.to_a.product(Tag.all.to_a).each do |asset, tag|
          create(:ai_tag, tag: tag, media_asset: asset)
        end
      end

      should "return 422 for true/false params that aren't true or false" do
        get ai_tags_path, params: { search: { is_posted: "abc" }}, as: :json
        assert_response 422
        assert_equal("is_posted must be true or false", response.parsed_body["message"])
      end

      should "return 422 for a tag_name param that isn't a string" do
        get ai_tags_path, params: { search: { tag_name: ["solo", "tagme"] }}, as: :json
        assert_response 422
        assert_equal("tag_name must be a string", response.parsed_body["message"])

        get ai_tags_path, params: { search: { tag_name: { a: "solo" }}}, as: :json
        assert_response 422
      end

      should "render the gallery view for anonymous users" do
        get ai_tags_path

        assert_response :success
        assert_select ".media-asset-preview"
      end

      should "show unposted assets when is_posted is false in a JSON request body" do
        post ai_tags_path, params: { search: { is_posted: false }}, headers: { "X-Http-Method-Override": "GET", "Accept": "text/html" }, as: :json

        assert_response :success
        assert_select ".media-asset-preview[data-id='#{@unposted_asset1.id}']"
        assert_select ".media-asset-preview[data-id='#{@posted_asset1.id}']", false
      end

      should "render the gallery view for Members" do
        get_auth ai_tags_path, @user

        assert_response :success
        assert_select ".media-asset-preview"
      end

      should "only enable the Add button for users who can edit tags" do
        create(:ai_tag, tag: create(:tag, name: "touhou"), media_asset: @posted_asset1)

        get_auth ai_tags_path(search: { tag_name: "touhou" }), @user
        assert_response :success
        assert_select "button:not([disabled])", text: "Add", count: 1

        get_auth ai_tags_path(search: { tag_name: "touhou" }), create(:banned_user)
        assert_response :success
        assert_select "button[disabled]", text: "Add", count: 1
        assert_select "button:not([disabled])", text: "Add", count: 0

        get ai_tags_path(search: { tag_name: "touhou" })
        assert_response :success
        assert_select "button[disabled]", text: "Add", count: 1
        assert_select "button:not([disabled])", text: "Add", count: 0
      end

      should "render the table view" do
        get_auth ai_tags_path(mode: "table"), @user

        assert_response :success
        assert_select "td a", text: "post ##{@post1.id}"
        assert_select "td a", text: "asset ##{@unposted_asset1.id}", count: 0
      end

      should "show the tags of posted assets for search[is_posted]=true" do
        get_auth ai_tags_path(search: { is_posted: true }), @user, as: :json

        assert_response :success
        assert_equal([@posted_asset1.id, @posted_asset2.id], response.parsed_body.pluck("media_asset_id").uniq.sort)
      end

      should "show the tags of unposted assets for search[is_posted]=false" do
        get_auth ai_tags_path(search: { is_posted: false }, mode: "table"), @user

        assert_response :success
        assert_select "td a", text: "asset ##{@unposted_asset1.id}"
        assert_select "td a", text: "asset ##{@posted_asset1.id}", count: 0
      end

      should "find the AI tags of posted assets by a post search, sorted by score" do
        post1 = create(:post)
        post2 = create(:post)
        post3 = create(:post)
        create(:comment, post: post1)
        create(:comment, post: post2)
        create(:ai_tag, media_asset: post1.media_asset, score: 60)
        create(:ai_tag, media_asset: post2.media_asset, score: 50)
        create(:ai_tag, media_asset: post3.media_asset, score: 70)
        create(:ai_tag, score: 80)

        get_auth ai_tags_path(format: :json, search: { is_posted: true, post_tags_match: "comments:>0", order: "score" }), @user
        assert_response :success
        assert_equal([post1.media_asset.id, post2.media_asset.id], response.parsed_body.pluck("media_asset_id"))

        get_auth ai_tags_path(format: :json, search: { is_posted: false, post_tags_match: "comments:>0", order: "score" }), @user
        assert_response :success
        assert_equal([], response.parsed_body)
      end

      should "work for search[has_post]" do
        get_auth ai_tags_path(search: { has_post: true }), @user, as: :json
        assert_response :success
        assert_equal(Post.pluck(:md5).sort, MediaAsset.where(id: response.parsed_body.pluck("media_asset_id")).pluck(:md5).sort)

        get_auth ai_tags_path(search: { has_post: false }), @user, as: :json
        assert_response :success
        assert_equal(0, Post.where(md5: MediaAsset.where(id: response.parsed_body.pluck("media_asset_id")).select(:md5)).count)
      end

      should "find the tags of unposted files with search[has_post]=false" do
        get ai_tags_path(search: { has_post: false }), as: :json
        assert_response :success
        assert_equal([@unposted_asset1.id, @unposted_asset2.id], response.parsed_body.pluck("media_asset_id").uniq.sort)

        get ai_tags_path(search: { has_post: true }), as: :json
        assert_response :success
        assert_equal([@posted_asset1.id, @posted_asset2.id], response.parsed_body.pluck("media_asset_id").uniq.sort)
      end

      should "search by tag name" do
        get ai_tags_path(search: { tag_name: "solo" }), as: :json
        assert_equal([@tag1.id], response.parsed_body.pluck("tag_id").uniq)

        get ai_tags_path(search: { tag_name: "rating:general" }), as: :json
        assert_equal([Tag.find_by!(name: "rating:g").id], response.parsed_body.pluck("tag_id").uniq)
      end

      should "find no AI tags for a tag that doesn't exist" do
        get ai_tags_path(search: { tag_name: "does_not_exist" }), as: :json
        assert_equal([], response.parsed_body)
      end

      should "order tags by score or by media asset" do
        AITag.where(media_asset: @posted_asset2).find_each { it.update!(score: 90) }
        AITag.where(media_asset: @unposted_asset1).find_each { it.update!(score: 50) }
        assets = [@posted_asset1, @posted_asset2, @unposted_asset1, @unposted_asset2].map(&:id)

        get ai_tags_path(search: { tag_name: "solo", order: "score" }), as: :json
        assert_equal([@posted_asset2, @unposted_asset1, @unposted_asset2, @posted_asset1].map(&:id), response.parsed_body.pluck("media_asset_id"))

        get ai_tags_path(search: { tag_name: "solo", order: "score_asc" }), as: :json
        assert_equal([@posted_asset1, @unposted_asset2, @unposted_asset1, @posted_asset2].map(&:id), response.parsed_body.pluck("media_asset_id"))

        get ai_tags_path(search: { tag_name: "solo", order: "media_asset_id" }), as: :json
        assert_equal(assets.reverse, response.parsed_body.pluck("media_asset_id"))

        get ai_tags_path(search: { tag_name: "solo", order: "media_asset_id_asc" }), as: :json
        assert_equal(assets, response.parsed_body.pluck("media_asset_id"))
      end

      should "return 410 for page=a<id> and page=b<id>, because AI tags don't have IDs" do
        get ai_tags_path(page: "b1", format: :json)
        assert_response 410
        assert_equal("You can't use page=b on this page.", response.parsed_body["message"])

        get ai_tags_path(page: "a0")
        assert_response 410
        assert_select "p", text: /You can't use page=a on this page\./
      end

      should "work for search[score_not]" do
        @ai_tag = AITag.first
        @ai_tag.update!(score: 0.5)

        get_auth ai_tags_path(search: { score_not: "1" }), @user, as: :json

        assert_response :success
        assert_equal([[@ai_tag.media_asset_id, @ai_tag.tag_id]], response.parsed_body.map { [it["media_asset_id"], it["tag_id"]] })
      end

      context "with deprecated tags" do
        setup do
          @deprecated_tag = create(:tag, name: "eyebrows_visible_through_hair", is_deprecated: true)
          @deprecated_ai_tag = create(:ai_tag, tag: @deprecated_tag, media_asset: @posted_asset1)
        end

        should "not show deprecated tags in the html view" do
          get_auth ai_tags_path, @user

          assert_response :success
          assert_select ".media-asset-preview[data-tag-id='#{@tag1.id}']"
          assert_select ".media-asset-preview[data-tag-id='#{@deprecated_tag.id}']", count: 0
        end

        should "include deprecated tags in the api" do
          get_auth ai_tags_path(format: :json, search: { tag_id: @deprecated_tag.id }), @user

          assert_response :success
          assert_equal([@deprecated_tag.id], response.parsed_body.pluck("tag_id"))
        end
      end
    end

    context "tag action" do
      setup do
        @post = create(:post, rating: "g")
        @tag = create(:tag, name: "touhou")
        @ai_tag = create(:ai_tag, media_asset: @post.media_asset, tag: @tag)
        @user = create(:user)
      end

      should "work for removing an AI tag" do
        @post.update!(tag_string: "touhou")
        put_auth tag_ai_tag_path(media_asset_id: @ai_tag.media_asset, tag_id: @ai_tag.tag), @user, params: { mode: "remove" }, xhr: true

        assert_response :success
        assert_equal(false, @post.reload.has_tag?("touhou"))
        assert_equal(DText.format_inline("Post ##{@post.id}: Removed [[touhou]]."), flash[:notice])
      end

      should "return 404 for IDs that aren't whole numbers" do
        put_auth tag_ai_tag_path(media_asset_id: "#{@ai_tag.media_asset_id}abc", tag_id: @ai_tag.tag_id), @user, params: { mode: "add" }, xhr: true
        assert_response 404

        put_auth tag_ai_tag_path(media_asset_id: @ai_tag.media_asset_id, tag_id: "#{@ai_tag.tag_id}abc"), @user, params: { mode: "add" }, xhr: true
        assert_response 404
      end

      should "show an error when the tag is added back by an implication" do
        create(:tag_implication, antecedent_name: "hakurei_reimu", consequent_name: "touhou")
        as(@user) { @post.update!(tag_string: "hakurei_reimu") }
        put_auth tag_ai_tag_path(media_asset_id: @ai_tag.media_asset, tag_id: @ai_tag.tag), @user, params: { mode: "remove" }, xhr: true

        assert_response :success
        assert_equal(true, @post.reload.has_tag?("touhou"))
        assert_js_notice(:error, "Couldn't update post ##{@post.id}: [[touhou]] could not be removed. Check for implications and try again")
      end

      should "work for adding an AI tag" do
        put_auth tag_ai_tag_path(media_asset_id: @ai_tag.media_asset, tag_id: @ai_tag.tag), @user, params: { mode: "add" }, xhr: true

        assert_response :success
        assert_equal(true, @post.reload.has_tag?("touhou"))
        assert_equal(DText.format_inline("Post ##{@post.id}: Added [[touhou]]."), flash[:notice])
      end

      should "show an error when the post's automatic tags don't allow the tag" do
        ai_tag = create(:ai_tag, media_asset: @post.media_asset, tag: create(:tag, name: "animated"))
        put_auth tag_ai_tag_path(media_asset_id: ai_tag.media_asset, tag_id: ai_tag.tag), @user, params: { mode: "add" }, xhr: true

        assert_response :success
        assert_equal(false, @post.reload.has_tag?("animated"))
        assert_js_notice(:error, "Couldn't update post ##{@post.id}: [[animated]] could not be added")
      end

      should "work for adding an aliased AI tag" do
        create(:tag_alias, antecedent_name: "touhou", consequent_name: "touhou_project")
        put_auth tag_ai_tag_path(media_asset_id: @ai_tag.media_asset, tag_id: @ai_tag.tag), @user, params: { mode: "add" }, xhr: true

        assert_response :success
        assert_equal(true, @post.reload.has_tag?("touhou_project"))
        assert_js_notice(:info, "Post ##{@post.id}: Added [[touhou]].")
      end

      should "work for adding a rating AI tag" do
        ai_tag = create(:ai_tag, media_asset: @post.media_asset, tag: build(:tag, name: "rating:e").tap { it.save!(validate: false) })
        put_auth tag_ai_tag_path(media_asset_id: ai_tag.media_asset, tag_id: ai_tag.tag), @user, params: { mode: "add" }, xhr: true

        assert_response :success
        assert_equal("e", @post.reload.rating)
        assert_js_notice(:info, "Post ##{@post.id}: Added [[rating:e]].")
      end

      should "keep an edit saved after the post was loaded" do
        stale_ai_tag = AITag.find_by!(media_asset_id: @ai_tag.media_asset_id, tag_id: @ai_tag.tag_id)
        stale_ai_tag.post.tag_string
        AITag.stubs(:find_by!).returns(stale_ai_tag)
        as(create(:user)) { @post.update!(tag_string: "zzzz") }

        put_auth tag_ai_tag_path(media_asset_id: @ai_tag.media_asset, tag_id: @ai_tag.tag), @user, params: { mode: "add" }, xhr: true

        assert_response :success
        assert_equal(true, @post.reload.has_tag?("touhou"))
        assert_equal(true, @post.has_tag?("zzzz"))
        assert_equal(1, Tag.find_by_name("zzzz").post_count)
      end

      should "not allow tagging a post that was banned after it was loaded" do
        stale_ai_tag = AITag.find_by!(media_asset_id: @ai_tag.media_asset_id, tag_id: @ai_tag.tag_id)
        stale_ai_tag.post.tag_string
        AITag.stubs(:find_by!).returns(stale_ai_tag)
        @post.ban!(create(:approver))

        put_auth tag_ai_tag_path(media_asset_id: @ai_tag.media_asset, tag_id: @ai_tag.tag), @user, params: { mode: "add" }, xhr: true

        assert_response 403
        assert_equal(false, @post.reload.has_tag?("touhou"))
      end

      should "work for adding a custom tag" do
        put_auth tag_ai_tag_path(media_asset_id: @ai_tag.media_asset, tag_id: @ai_tag.tag), @user, params: { tag: "rating:e" }, xhr: true

        assert_response :success
        assert_equal("e", @post.reload.rating)
        assert_equal(DText.format_inline("Post ##{@post.id}: Reverted to [[rating:e]]."), flash[:notice])
      end

      should "return 400 for a tag param that isn't a single value" do
        put_auth tag_ai_tag_path(media_asset_id: @ai_tag.media_asset, tag_id: @ai_tag.tag), @user, params: { tag: ["solo"] }, xhr: true
        assert_response 400

        put_auth tag_ai_tag_path(media_asset_id: @ai_tag.media_asset, tag_id: @ai_tag.tag), @user, params: { tag: { a: "solo" }}, xhr: true
        assert_response 400

        put_auth "#{tag_ai_tag_path(media_asset_id: @ai_tag.media_asset, tag_id: @ai_tag.tag)}?tag[]", @user, xhr: true
        assert_response 400

        assert_equal(false, @post.reload.has_tag?("solo"))
        assert_equal(false, @post.has_tag?(@ai_tag.tag.name))
      end

      should "show an error message for an invalid parent: metatag" do
        put_auth tag_ai_tag_path(media_asset_id: @ai_tag.media_asset, tag_id: @ai_tag.tag), @user, params: { tag: "parent:abc" }, xhr: true

        assert_response :success
        assert_nil(@post.reload.parent_id)
        assert_match(/Couldn't update.*parent:abc is not a valid post ID/, flash[:notice])
        assert_js_notice(:error, "Couldn't update post ##{@post.id}: Could not update parent (parent:abc is not a valid post ID)")
      end

      should "not allow unauthorized users to edit tags" do
        put tag_ai_tag_path(media_asset_id: @ai_tag.media_asset, tag_id: @ai_tag.tag), params: { mode: "add" }, xhr: true

        assert_response 403
        assert_equal(false, @post.reload.has_tag?("touhou"))
      end

      should "show an error message if the post couldn't be updated" do
        @post.update_columns(rating: "x") # rubocop:disable Rails/SkipsModelValidations
        put_auth tag_ai_tag_path(media_asset_id: @ai_tag.media_asset, tag_id: @ai_tag.tag), @user, params: { mode: "add" }, xhr: true

        assert_response :success
        assert_equal(false, @post.reload.has_tag?("touhou"))
        assert_match(/Couldn't update/, flash[:notice])
      end

      should "still show the Add button when adding the tag fails" do
        ai_tag = create(:ai_tag, media_asset: @post.media_asset, tag: create(:tag, name: "solo"))
        Danbooru.config.stubs(:rate_limits_enabled?).returns(true)

        stub_const(Post, :MAX_CHANGED_TAGS, 1) do
          put_auth tag_ai_tag_path(media_asset_id: @ai_tag.media_asset, tag_id: @ai_tag.tag), @user, params: { mode: "add" }, xhr: true
          assert_match(/>Remove</, response.body)

          put_auth tag_ai_tag_path(media_asset_id: ai_tag.media_asset, tag_id: ai_tag.tag), @user, params: { mode: "add" }, xhr: true
        end

        assert_match(/add or remove more than 1 tags/, response.body)
        assert_equal(false, @post.reload.has_tag?("solo"))
        assert_match(/>Add</, response.body)
      end
    end
  end
end
