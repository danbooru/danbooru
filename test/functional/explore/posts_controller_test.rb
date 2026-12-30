require "test_helper"

module Explore
  class PostsControllerTest < ActionDispatch::IntegrationTest
    context "in all cases" do
      setup do
        @post = create(:post)
        Danbooru.config.stubs(:reportbooru_server).returns("http://localhost:1234")
      end

      context "#popular" do
        should "show today's posts by default" do
          get popular_explore_posts_path

          assert_response :success
          assert_select "#post_#{@post.id}"
        end

        should "show today's posts for a blank date" do
          get popular_explore_posts_path(date: "")

          assert_response :success
          assert_select "#post_#{@post.id}"
        end

        should "only show posts from the given date" do
          get popular_explore_posts_path(date: "2020-01-02")

          assert_response :success
          assert_select "h1", text: "Popular: January 02, 2020"
          assert_select "#post_#{@post.id}", count: 0
        end

        should "show the first and last day of the week" do
          get popular_explore_posts_path(date: "2020-12-09", scale: "week")

          assert_response :success
          assert_select "h1", text: "Popular: December 07, 2020 - December 13, 2020"
        end

        should "show the month and link to the months before and after it" do
          get popular_explore_posts_path(date: "2020-01-31", scale: "month")

          assert_response :success
          assert_select "h1", text: "Popular: January 2020"
          assert_select "a[href*='date=2019-12-31'][href*='scale=month']"
          assert_select "a[href*='date=2020-02-29'][href*='scale=month']"
        end

        should "fail for an invalid date" do
          get popular_explore_posts_path(date: "abc")
          assert_response 422

          get popular_explore_posts_path(date: "2020-13-45")
          assert_response 422

          get popular_explore_posts_path(date: "1" * 200)
          assert_response 422

          get popular_explore_posts_path(date: ["2020-01-02"])
          assert_response 422
        end

        should "work for the first and last dates" do
          get popular_explore_posts_path(date: "0000-01-01", scale: "week")
          assert_response :success

          get popular_explore_posts_path(date: "0000-01-01", scale: "month"), as: :json
          assert_response :success
          assert_equal([], response.parsed_body)

          get popular_explore_posts_path(date: "9999-12-31", scale: "month")
          assert_response :success

          get popular_explore_posts_path(date: "9999-12-31", scale: "week"), as: :json
          assert_response :success
          assert_equal([], response.parsed_body)
        end

        should "link to a next page that works" do
          get popular_explore_posts_path(date: "9999-12-30")
          get css_select("#paginator-next").first["href"]
          assert_response :success
        end

        should "use the site's time zone for the current date" do
          travel_to(Time.zone.local(2026, 11, 7, 20, 0)) do
            @post = create(:post)
            get popular_explore_posts_path, as: :json

            assert_response :success
            assert_equal([@post.id], response.parsed_body.pluck("id"))
          end
        end

        context "for a user in another time zone" do
          setup do
            @user = create(:user, time_zone: "Tokyo")
            @zone = Time.find_zone!("Tokyo")
          end

          # Requests set Time.zone to the user's time zone.
          teardown { Time.zone = nil } # rubocop:disable Rails/TimeZoneAssignment

          should "start and end the day, week, and month at midnight in the user's time zone" do
            # June 1, 2020 is a Monday.
            before = create(:post, created_at: @zone.local(2020, 5, 31, 23, 30), score: 1)
            after = create(:post, created_at: @zone.local(2020, 6, 1, 0, 30), score: 2)

            get_auth popular_explore_posts_path(date: "2020-05-31", scale: "day"), @user, as: :json
            assert_equal([before.id], response.parsed_body.pluck("id"))
            get_auth popular_explore_posts_path(date: "2020-06-01", scale: "day"), @user, as: :json
            assert_equal([after.id], response.parsed_body.pluck("id"))

            get_auth popular_explore_posts_path(date: "2020-05-31", scale: "week"), @user, as: :json
            assert_equal([before.id], response.parsed_body.pluck("id"))
            get_auth popular_explore_posts_path(date: "2020-06-01", scale: "week"), @user, as: :json
            assert_equal([after.id], response.parsed_body.pluck("id"))

            get_auth popular_explore_posts_path(date: "2020-05-31", scale: "month"), @user, as: :json
            assert_equal([before.id], response.parsed_body.pluck("id"))
            get_auth popular_explore_posts_path(date: "2020-06-01", scale: "month"), @user, as: :json
            assert_equal([after.id], response.parsed_body.pluck("id"))
          end

          should "not show a post created at midnight on two pages" do
            post = create(:post, created_at: @zone.local(2020, 6, 1))

            get_auth popular_explore_posts_path(date: "2020-05-31"), @user, as: :json
            assert_equal([], response.parsed_body)

            get_auth popular_explore_posts_path(date: "2020-06-01"), @user, as: :json
            assert_equal([post.id], response.parsed_body.pluck("id"))
          end

          should "show the current week by default" do
            travel_to(@zone.local(2020, 6, 1, 0, 30)) do
              post = create(:post)
              get_auth popular_explore_posts_path(scale: "week"), @user, as: :json

              assert_response :success
              assert_equal([post.id], response.parsed_body.pluck("id"))
            end
          end
        end

        context "the limit param" do
          setup do
            create(:post)
            @user = create(:user, per_page: 2)
          end

          should "use the user's per page setting by default" do
            get_auth popular_explore_posts_path, @user, as: :json
            assert_equal(2, response.parsed_body.size)
          end

          should "use the limit param" do
            get_auth popular_explore_posts_path(limit: 1), @user, as: :json
            assert_equal(1, response.parsed_body.size)
          end

          should "use the user's per page setting for a blank limit param" do
            get_auth popular_explore_posts_path(limit: ""), @user, as: :json
            assert_equal(2, response.parsed_body.size)
          end
        end
      end

      context "#viewed" do
        should "render" do
          stub_request(:get, "http://localhost:1234/post_views/rank?date=#{Time.zone.today}").to_return_json(body: [[@post.id, 100]])
          get viewed_explore_posts_path
          assert_response :success
          assert_select "#post_#{@post.id}"
        end

        should "default to the date in the site's time zone, not the user's" do
          user = create(:user, time_zone: "Tokyo")

          Time.use_zone(Time.zone_default) do # Restore the time zone after the request changes it.
            travel_to(Time.zone.local(2026, 11, 7, 20, 0)) do
              stub_request(:get, "http://localhost:1234/post_views/rank?date=2026-11-07").to_return_json(body: [[@post.id, 100]])
              get_auth viewed_explore_posts_path, user

              assert_response :success
              assert_select "h1", text: "Most Viewed - 2026-11-07"
              assert_select "#post_#{@post.id}"
            end
          end
        end

        should "use the date param" do
          stub_request(:get, "http://localhost:1234/post_views/rank?date=2020-01-02").to_return_json(body: [[@post.id, 100]])
          get viewed_explore_posts_path(date: "2020-01-02")

          assert_response :success
          assert_select "#post_#{@post.id}"
        end

        should "hide deleted posts on the page, but return them in the API, like post searches" do
          deleted_post = create(:post, is_deleted: true)
          stub_request(:get, "http://localhost:1234/post_views/rank?date=2020-01-02").to_return_json(body: [[deleted_post.id, 200], [@post.id, 100]])

          get viewed_explore_posts_path(date: "2020-01-02")
          assert_response :success
          assert_select "#post_#{@post.id}"
          assert_select "#post_#{deleted_post.id}", count: 0

          get viewed_explore_posts_path(date: "2020-01-02"), as: :json
          assert_response :success
          assert_equal([deleted_post.id, @post.id], response.parsed_body.pluck("id"))

          get posts_path, as: :json
          assert_response :success
          assert_equal([deleted_post.id, @post.id], response.parsed_body.pluck("id"))
        end
      end

      context "#searches" do
        should "render" do
          stub_request(:get, "http://localhost:1234/post_searches/rank?date=#{Time.zone.today}").to_return_json(body: [["1girl", 100], ["original", 50]])
          get searches_explore_posts_path
          assert_response :success
          assert_select "tbody tr", count: 2
        end

        should "default to the date in the site's time zone, not the user's" do
          user = create(:user, time_zone: "Tokyo")

          Time.use_zone(Time.zone_default) do # Restore the time zone after the request changes it.
            travel_to(Time.zone.local(2026, 11, 7, 20, 0)) do
              stub_request(:get, "http://localhost:1234/post_searches/rank?date=2026-11-07").to_return_json(body: [["1girl", 100], ["original", 50]])
              get_auth searches_explore_posts_path, user

              assert_response :success
              assert_select "h1", text: "Popular Searches - 2026-11-07"
              assert_select "tbody tr", count: 2
            end
          end
        end

        should "return popular searches as JSON and XML" do
          stub_request(:get, "http://localhost:1234/post_searches/rank?date=2020-01-02").to_return_json(body: [["1girl", 100.0], ["original", 50.0]])

          get searches_explore_posts_path(date: "2020-01-02", format: :json)
          assert_response :success
          assert_equal([["1girl", 100.0], ["original", 50.0]], response.parsed_body)

          get searches_explore_posts_path(date: "2020-01-02", format: :xml)
          assert_response :success
          assert_includes(response.body, "1girl")
        end
      end

      context "#missed_searches" do
        should "render" do
          stub_request(:get, "http://localhost:1234/missed_searches").to_return(body: "1girl 100\noriginal 50")
          get missed_searches_explore_posts_path
          assert_response :success
          assert_select "tbody tr", count: 2
        end

        should "return missed searches as JSON and XML" do
          stub_request(:get, "http://localhost:1234/missed_searches").to_return(body: "1girl 100\noriginal 50")

          get missed_searches_explore_posts_path(format: :json)
          assert_response :success
          assert_equal([["1girl", 100], ["original", 50]], response.parsed_body)

          get missed_searches_explore_posts_path(format: :xml)
          assert_response :success
          assert_includes(response.body, "1girl")
        end
      end
    end
  end
end
