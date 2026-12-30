require "test_helper"

class PostNavbarComponentTest < ViewComponent::TestCase
  def render_post_navbar(post, **options)
    render_inline(PostNavbarComponent.new(post: post, **options))
  end

  setup do
    @post = create(:post)
    @user = create(:gold_user)
  end

  context "The PostNavbarComponent" do
    context "for a post with a search" do
      should "render" do
        render_post_navbar(@post, current_user: @user, search: "touhou")

        assert_css(".search-navbar", text: "Search: touhou")
      end

      should "not show the search navbar when the search has a custom order" do
        render_post_navbar(@post, current_user: @user, search: "touhou order:score")

        assert_no_css(".search-navbar")
      end

      should "not show the search navbar for an ordpool: search with another term" do
        as(@user) { create(:pool, name: "Foo", post_ids: [@post.id]) }
        render_post_navbar(@post, current_user: @user, search: "ordpool:foo status:any")

        assert_no_css(".search-navbar")
      end
    end

    context "for a post with pools" do
      setup do
        as(@user) do
          @pool1 = create(:pool, category: "series")
          @pool2 = create(:pool, category: "collection")
          @post.update(tag_string: "touhou pool:#{@pool1.id} pool:#{@pool2.id}")
        end
      end

      should "render" do
        render_post_navbar(@post, current_user: @user)

        assert_css(".pool-name", text: "Pool: #{@pool1.pretty_name}")
        assert_css(".pool-name", text: "Pool: #{@pool2.pretty_name}")
      end

      should "not show deleted pools" do
        as(@user) { @pool1.update!(is_deleted: true) }
        render_post_navbar(@post, current_user: @user)

        assert_css(".pool-navbar", count: 1)
        assert_css(".pool-name", text: "Pool: #{@pool2.pretty_name}")
      end

      should "list the selected pool first, then series pools" do
        render_post_navbar(@post, current_user: @user)
        assert_equal(["Pool: #{@pool1.pretty_name}", "Pool: #{@pool2.pretty_name}"], page.all(".pool-name").map { |name| name.text.strip })

        render_post_navbar(@post, current_user: @user, search: "pool:#{@pool2.id}")
        assert_equal(["Pool: #{@pool2.pretty_name}", "Pool: #{@pool1.pretty_name}"], page.all(".pool-name").map { |name| name.text.strip })
      end

      should "highlight the selected pool when doing a pool:<id> search" do
        render_post_navbar(@post, current_user: @user, search: "pool:#{@pool1.id}")

        assert_css(".pool-navbar[data-selected=true] .pool-name", text: "Pool: #{@pool1.pretty_name}")
        assert_css(".pool-navbar[data-selected=false] .pool-name", text: "Pool: #{@pool2.pretty_name}")
      end

      should "highlight the selected pool when doing a pool:<name> search" do
        render_post_navbar(@post, current_user: @user, search: "pool:#{@pool1.name}")

        assert_css(".pool-navbar[data-selected=true] .pool-name", text: "Pool: #{@pool1.pretty_name}")
        assert_css(".pool-navbar[data-selected=false] .pool-name", text: "Pool: #{@pool2.pretty_name}")
      end

      should "show the search navbar when doing a 'pool:<name> + tag' search" do
        render_post_navbar(@post, current_user: @user, search: "pool:#{@pool1.name} touhou")

        assert_css(".search-navbar", text: "Search: pool:#{@pool1.name} touhou")
        assert_css(".pool-navbar[data-selected=false] .pool-name", text: "Pool: #{@pool1.pretty_name}")
        assert_css(".pool-navbar[data-selected=false] .pool-name", text: "Pool: #{@pool2.pretty_name}")
      end
    end

    context "for a post with favgroups" do
      setup do
        as(@user) do
          @favgroup1 = create(:favorite_group, creator: @user, post_ids: [@post.id])
          @favgroup2 = create(:private_favorite_group, creator: @user, post_ids: [@post.id])
        end
      end

      should "render" do
        render_post_navbar(@post, current_user: @user, search: "favgroup:#{@favgroup1.id}")

        assert_css(".favgroup-name", text: "Favgroup: #{@favgroup1.pretty_name}")
        assert_css(".favgroup-name", text: "Favgroup: #{@favgroup2.pretty_name}")
      end

      should "link to the previous and next posts in the favgroup" do
        previous_post = create(:post)
        next_post = create(:post)
        as(@user) { @favgroup1.update!(post_ids: [create(:post).id, previous_post.id, @post.id, next_post.id]) }

        render_post_navbar(@post, current_user: @user, search: "favgroup:#{@favgroup1.id}")

        assert_css(".favgroup-navbar[data-selected=true] a[rel~=prev][href^='/posts/#{previous_post.id}?']")
        assert_css(".favgroup-navbar[data-selected=true] a[rel~=next][href^='/posts/#{next_post.id}?']")
        assert_no_css(".favgroup-navbar[data-selected=false] a[href^='/posts/']")
      end

      should "highlight the selected favgroup when doing a favgroup:<id> search" do
        render_post_navbar(@post, current_user: @user, search: "favgroup:#{@favgroup1.id}")

        assert_css(".favgroup-navbar[data-selected=true] .favgroup-name", text: "Favgroup: #{@favgroup1.pretty_name}")
        assert_css(".favgroup-navbar[data-selected=false] .favgroup-name", text: "Favgroup: #{@favgroup2.pretty_name}")
      end

      should "highlight the selected favgroup when doing a favgroup:<name> search" do
        render_post_navbar(@post, current_user: @user, search: "favgroup:#{@favgroup1.name}")

        assert_css(".favgroup-navbar[data-selected=true] .favgroup-name", text: "Favgroup: #{@favgroup1.pretty_name}")
        assert_css(".favgroup-navbar[data-selected=false] .favgroup-name", text: "Favgroup: #{@favgroup2.pretty_name}")
      end

      should "show public favgroups that belong to another user when doing a favgroup:<id> search" do
        render_post_navbar(@post, current_user: create(:user), search: "favgroup:#{@favgroup1.id}")

        assert_css(".favgroup-navbar[data-selected=true] .favgroup-name", text: "Favgroup: #{@favgroup1.pretty_name}")
      end

      should "not show private favgroups that belong to another user when doing a favgroup:<id> search" do
        render_post_navbar(@post, current_user: create(:user), search: "favgroup:#{@favgroup2.id}")

        assert_css(".favgroup-navbar .favgroup-name", count: 0)
      end

      should "show the search navbar when doing a 'favgroup:<id> + tag' search" do
        render_post_navbar(@post, current_user: @user, search: "favgroup:#{@favgroup1.name} touhou")

        assert_css(".search-navbar", text: "Search: favgroup:#{@favgroup1.name} touhou")
        assert_css(".favgroup-navbar[data-selected=false] .favgroup-name", text: "Favgroup: #{@favgroup1.pretty_name}")
        assert_css(".favgroup-navbar[data-selected=false] .favgroup-name", text: "Favgroup: #{@favgroup2.pretty_name}")
      end
    end
  end
end
