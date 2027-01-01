require "test_helper"

class ReportsControllerTest < ActionDispatch::IntegrationTest
  context "The reports controller" do
    setup do
      @user = create(:user)
    end

    context "index action" do
      should "list the reports for anonymous users" do
        get reports_path

        assert_response :success
        assert_select "a[href='#{report_path("posts", search: { period: "day" })}']", text: "Posts"
        assert_select "a[href='#{report_path("users", search: { period: "day" })}']", text: "Users"
      end
    end

    context "show action" do
      should "render the access denied page for anonymous users" do
        get report_path("posts")

        assert_response 403
      end

      should "work for every report and group" do
        {
          "posts" => %w[uploader uploader.level approver rating is_deleted],
          "post_approvals" => %w[user],
          "post_appeals" => %w[creator status],
          "post_flags" => %w[status],
          "post_replacements" => %w[creator],
          "post_votes" => %w[],
          "media_assets" => %w[file_ext status],
          "pools" => %w[category is_deleted],
          "comments" => %w[creator do_not_bump_post is_deleted is_sticky],
          "comment_votes" => %w[],
          "forum_posts" => %w[creator is_deleted],
          "bulk_update_requests" => %w[user approver status],
          "tag_aliases" => %w[status approver],
          "tag_implications" => %w[status approver],
          "artist_versions" => %w[updater],
          "artist_commentary_versions" => %w[updater],
          "note_versions" => %w[updater],
          "wiki_page_versions" => %w[updater],
          "mod_actions" => %w[creator category subject_type],
          "bans" => %w[banner duration],
          "users" => %w[level],
        }.each do |report, groups|
          [nil, *groups].each do |group|
            get_auth report_path(report, search: { group: group }.compact), @user
            assert_response :success, "#{report} grouped by #{group.inspect}"

            get_auth report_path(report, search: { group: group, period: "day" }.compact), @user
            assert_response :success, "#{report} grouped by #{group.inspect} over time"
          end
        end
      end

      context "posts report" do
        setup do
          @post = create(:post)
        end

        should "render" do
          get_auth report_path("posts"), @user

          assert_response :success
          assert_select "h1", text: "Posts Report"
          assert_select "form input[name='search[tags]']"
        end

        should "link to the table view when there's a chart" do
          get_auth report_path("posts", search: { period: "day" }), @user

          assert_response :success
          assert_select ".line-chart"
          assert_select "a", text: "Table", count: 1
        end

        should "keep the report's options when switching between the chart and the table" do
          get_auth report_path("posts", search: { mode: "chart", period: "day", tags: "touhou" }), @user
          assert_response :success
          assert_select ".line-chart"

          get css_select("a").find { |link| link.text == "Table" }["href"]
          assert_response :success
          assert_select ".line-chart", count: 0
          assert_equal({ "mode" => "table", "period" => "day", "tags" => "touhou" }, request.query_parameters["search"])

          get css_select("a").find { |link| link.text == "Chart" }["href"]
          assert_response :success
          assert_select ".line-chart"
          assert_equal({ "mode" => "chart", "period" => "day", "tags" => "touhou" }, request.query_parameters["search"])
        end

        context "with posts by several uploaders" do
          setup do
            @alice = create(:user, name: "alice")
            @bob = create(:gold_user, name: "bob_smith")

            create_list(:post, 2, uploader: @alice, created_at: Time.utc(2020, 1, 15, 12))
            create(:post, uploader: @bob, created_at: Time.utc(2020, 2, 15, 12))
            create(:post, uploader: @bob, created_at: Time.utc(2020, 3, 15, 12))

            @dates = { from: "2020-01-01", to: "2020-02-28" }
          end

          should "count the posts in each period" do
            get_auth report_path("posts", format: :json, search: { **@dates, period: "month" }), @user

            assert_response :success
            assert_equal([{ "date" => "2020-02-01", "posts" => 1 }, { "date" => "2020-01-01", "posts" => 2 }], response.parsed_body)
          end

          should "count the posts in each group" do
            get_auth report_path("posts", format: :json, search: { **@dates, group: "uploader" }), @user

            assert_response :success
            assert_equal([{ "uploader" => "alice", "posts" => 2 }, { "uploader" => "bob smith", "posts" => 1 }], response.parsed_body)
          end

          should "only show the biggest groups" do
            get_auth report_path("posts", format: :json, search: { **@dates, group: "uploader", group_limit: 1 }), @user

            assert_response :success
            assert_equal([{ "uploader" => "alice", "posts" => 2 }], response.parsed_body)
          end

          should "count the posts in each period and group" do
            get_auth report_path("posts", format: :json, search: { **@dates, period: "month", group: "uploader" }), @user

            assert_response :success
            assert_equal([
              { "date" => "2020-02-01", "alice" => 0, "bob smith" => 1 },
              { "date" => "2020-01-01", "alice" => 2, "bob smith" => 0 },
            ], response.parsed_body)
          end

          should "count the posts grouped by an associated attribute" do
            get_auth report_path("posts", format: :json, search: { **@dates, group: "uploader.level" }), @user

            assert_response :success
            assert_equal([{ "level" => "Member", "posts" => 2 }, { "level" => "Gold", "posts" => 1 }], response.parsed_body)
          end

          should "count the posts grouped by an associated attribute over time" do
            get_auth report_path("posts", format: :json, search: { **@dates, group: "uploader.level", period: "month" }), @user

            assert_response :success
            assert_equal([
              { "date" => "2020-02-01", "Member" => 0, "Gold" => 1 },
              { "date" => "2020-01-01", "Member" => 2, "Gold" => 0 },
            ], response.parsed_body)
          end

          should "only count the posts that match a nested search" do
            get_auth report_path("posts", format: :json, search: { **@dates, uploader: { name: "bob_smith" }}), @user

            assert_response :success
            assert_equal([{ "posts" => 1 }], response.parsed_body)
          end

          should "only count the named uploader's posts when grouping by uploader level" do
            get_auth report_path("posts", format: :json, search: { **@dates, group: "uploader.level", uploader_name: "alice" }), @user
            assert_response :success
            assert_equal([{ "level" => "Member", "posts" => 2 }], response.parsed_body)

            get_auth report_path("posts", format: :json, search: { **@dates, group: "uploader.level", period: "month", uploader_name: "alice" }), @user
            assert_response :success
            assert_equal([{ "date" => "2020-02-01", "Member" => 0 }, { "date" => "2020-01-01", "Member" => 2 }], response.parsed_body)
          end

          should "not show any groups when no posts match the search" do
            get_auth report_path("posts", format: :json, search: { **@dates, tags: "does_not_exist", group: "uploader" }), @user

            assert_response :success
            assert_equal([], response.parsed_body)
          end
        end

        should "fail for oversized group limits" do
          create(:post)

          get_auth report_path("posts", search: { group: "uploader", group_limit: 9_999_999, period: "second", from: 10.years.ago.to_date.iso8601, to: Time.zone.now.to_date.iso8601 }), @user

          assert_response 422
          assert_select "p", text: "Error: The group limit can't be more than 200."
        end

        should "fail when the date range is too long for the period" do
          get_auth report_path("posts", search: { period: "day", from: 10.years.ago.to_date.iso8601, to: Time.zone.now.to_date.iso8601 }), @user

          assert_response 422
          assert_select "p", text: "Error: The date range can't be longer than 2000 days. Choose a longer period or a shorter date range."
        end

        should "work for the first and last dates" do
          get_auth report_path("posts", format: :json, search: { from: "0000-01-01", to: "9999-12-31" }), @user
          assert_response :success
          assert_equal([{ "posts" => 1 }], response.parsed_body)

          get_auth report_path("posts", format: :json, search: { from: "9999-12-31", to: "9999-12-31", period: "day" }), @user
          assert_response :success

          get_auth report_path("posts", format: :json, search: { from: "0000-01-01", to: "0000-12-31", period: "month" }), @user
          assert_response :success

          get_auth report_path("posts", format: :json, search: { from: "0000-01-01", to: "9999-12-31", period: "year" }), @user
          assert_response 422
          assert_match(/date range can't be longer/, response.parsed_body["message"])
        end

        should "ignore params that aren't strings" do
          get_auth report_path("posts", search: { period: ["day"] }), @user
          assert_response :success

          get_auth report_path("posts", search: { group: ["a"] }), @user
          assert_response :success

          get_auth report_path("posts", search: { group_limit: ["1"] }), @user
          assert_response :success

          get_auth report_path("posts", search: { columns: { a: 1 }}), @user
          assert_response :success

          get_auth report_path("posts", search: { mode: ["a"] }), @user
          assert_response :success
        end

        should "fail for an invalid date" do
          get_auth report_path("posts", search: { from: "abc" }), @user
          assert_response 422
          assert_select "p", text: "Error: abc is not a valid date"

          get_auth report_path("posts", search: { period: "day", to: "2020-13-45" }), @user
          assert_response 422
          assert_select "p", text: "Error: 2020-13-45 is not a valid date"

          get_auth report_path("posts", search: { period: "day", from: "1.month.ago" }), @user
          assert_response 422
          assert_select "p", text: "Error: 1.month.ago is not a valid date"

          get_auth report_path("posts", search: { from: "1" * 200 }), @user
          assert_response 422
          assert_select "p", text: "Error: #{"1" * 97}... is not a valid date"
        end

        should "work without any search params" do
          travel_to(Time.zone.local(2026, 3, 31, 23, 30)) do
            get_auth report_path("posts"), @user

            assert_response :success
            assert_select "#search_from[value=?]", "2026-02-28"
            assert_select "#search_to[value=?]", "2026-03-31"
          end
        end

        should "show the parsed dates in the search form" do
          get_auth report_path("posts", search: { from: "2020-1-2 12:00", to: "2020-2-3", tags: "touhou", mode: "table" }), @user

          assert_response :success
          assert_select "#search_from[value=?]", "2020-01-02"
          assert_select "#search_to[value=?]", "2020-02-03"
          assert_select "#search_tags[value=?]", "touhou"
          assert_select "#search_mode[value=?]", "table"
        end

        should "not show non-string params in the search form" do
          get_auth report_path("posts", search: { mode: ["table"], group: ["uploader"] }), @user

          assert_response :success
          assert_select "#search_mode:not([value])"

          get_auth report_path("posts", search: { from: ["2020-01-01"], to: { a: 1 }}), @user
          assert_response :success

          get_auth report_path("posts", search: { tags: ["touhou"] }), @user
          assert_response 422
        end

        should "count the whole first day when given a date and time" do
          create(:post, created_at: Time.find_zone(@user.time_zone).local(2020, 1, 1, 6))
          get_auth report_path("posts", format: :json, search: { from: "2020-1-1 12:00", to: "2020-01-31", period: "day" }), @user

          assert_response :success
          assert_equal(31, response.parsed_body.size)
          assert_equal({ "date" => "2020-01-01", "posts" => 1 }, response.parsed_body.last)
        end

        should "count the posts in each period grouped by a true/false attribute" do
          create(:post, created_at: Time.utc(2026, 5, 9, 12))
          create_list(:post, 2, created_at: Time.utc(2026, 5, 9, 12), is_deleted: true)
          get_auth report_path("posts", format: :json, search: { group: "is_deleted", period: "day", from: "2026-05-08", to: "2026-05-10" }), @user

          assert_response :success
          assert_equal([
            { "date" => "2026-05-10", "true" => 0, "false" => 0 },
            { "date" => "2026-05-09", "true" => 2, "false" => 1 },
            { "date" => "2026-05-08", "true" => 0, "false" => 0 },
          ], response.parsed_body)
        end

        should "count the posts in each period and group for searches with an order: or ordfav: metatag" do
          alice = create(:user, name: "alice")
          favorite = create(:post, uploader: alice, created_at: Time.utc(2026, 5, 9, 12))
          create(:post, uploader: alice, created_at: Time.utc(2026, 5, 10, 12))
          create(:favorite, post: favorite, user: alice)
          search = { group: "uploader", period: "month", from: "2026-05-01", to: "2026-05-31" }

          get_auth report_path("posts", format: :json, search: { **search, tags: "order:score" }), @user
          assert_response :success
          assert_equal([{ "date" => "2026-05-01", "alice" => 2 }], response.parsed_body)

          get_auth report_path("posts", format: :json, search: { **search, tags: "order:comment_bumped" }), @user
          assert_response :success
          assert_equal([{ "date" => "2026-05-01", "alice" => 2 }], response.parsed_body)

          get_auth report_path("posts", format: :json, search: { **search, tags: "ordfav:alice" }), @user
          assert_response :success
          assert_equal([{ "date" => "2026-05-01", "alice" => 1 }], response.parsed_body)
        end

        should "work with searches by comment count" do
          post = create(:post, uploader: create(:gold_user), created_at: Time.utc(2020, 1, 15, 12))
          create(:post, uploader: @user, created_at: Time.utc(2020, 1, 15, 12))
          create(:comment, post: post)
          search = { from: "2020-01-01", to: "2020-01-31", period: "month", group: "uploader.level" }

          get_auth report_path("posts", format: :json, search: { **search, tags: "comment_count:>0" }), @user
          assert_response :success
          assert_equal([{ "date" => "2020-01-01", "Gold" => 1 }], response.parsed_body)

          get_auth report_path("posts", format: :json, search: { **search, tags: "order:comment_count" }), @user
          assert_response :success
          assert_equal([{ "date" => "2020-01-01", "Gold" => 1, "Member" => 1 }], response.parsed_body)
        end

        should "fail for an invalid period" do
          get_auth report_path("posts", search: { period: "decade" }), @user

          assert_response 422
          assert_select "p", text: "Error: The period must be one of: second, minute, hour, day, week, month, year."
        end

        should "keep the dates when grouping by a user named date over time" do
          uploader = create(:user, name: "date")
          post = create(:post, uploader: uploader, created_at: Time.utc(2026, 11, 1, 12))

          get_auth report_path("posts", format: :json, search: { id: post.id, group: "uploader", period: "day", from: "2026-11-01", to: "2026-11-01" }), @user

          assert_response :success
          assert_equal([{ "date" => "2026-11-01", "date_posts" => 1 }], response.parsed_body)
        end

        should "show an All Time link that fills in the from field with post #1's creation date" do
          Post.delete_all
          post1 = create(:post, id: 1, created_at: Time.utc(2026, 12, 8, 12))

          get_auth report_path("posts"), @user

          assert_response :success
          assert_select "a", text: "All Time" do |links|
            date = post1.created_at.in_time_zone(@user.time_zone).to_date.iso8601
            assert_includes links.first["x-on:click.prevent"], date
          end
        end

        should "not show an All Time link when no posts exist" do
          Post.delete_all

          get_auth report_path("posts"), @user

          assert_response :success
          assert_select "a", text: "All Time", count: 0
        end

        context "for a user in another time zone" do
          setup do
            Post.delete_all
            @user.update!(time_zone: "Tokyo")

            create(:post, created_at: Time.utc(2026, 10, 31, 14, 59)) # 2026-10-31 23:59 JST
            create(:post, created_at: Time.utc(2026, 10, 31, 15, 0))  # 2026-11-01 00:00 JST
            create(:post, created_at: Time.utc(2026, 10, 31, 16, 0))  # 2026-11-01 01:00 JST
            create(:post, created_at: Time.utc(2026, 11, 21, 14, 59)) # 2026-11-21 23:59 JST
            create(:post, created_at: Time.utc(2026, 11, 21, 15, 0))  # 2026-11-22 00:00 JST
          end

          should "count whole days in the user's time zone" do
            get_auth report_path("posts", format: :json, search: { from: "2026-11-01", to: "2026-11-21" }), @user

            assert_response :success
            assert_equal([3], response.parsed_body.pluck("posts"))
          end

          should "count the same posts as a date: search" do
            get_auth posts_counts_path(format: :json, tags: "date:2026-11-01..2026-11-21"), @user

            assert_response :success
            assert_equal(3, response.parsed_body.dig("counts", "posts"))
          end

          should "group days in the user's time zone" do
            get_auth report_path("posts", format: :json, search: { from: "2026-11-01", to: "2026-11-21", period: "day" }), @user

            assert_response :success
            rows = response.parsed_body.index_by { |row| row["date"] }
            assert_equal(21, rows.size)
            assert_equal(2, rows["2026-11-01"]["posts"])
            assert_equal(1, rows["2026-11-21"]["posts"])
            assert_equal(3, rows.values.pluck("posts").sum)
          end
        end

        context "for a user in Eastern Time" do
          setup do
            @user.update!(time_zone: "Eastern Time (US & Canada)")
            @zone = Time.find_zone!("Eastern Time (US & Canada)")
          end

          should "count every post on the last day in reports by day" do
            create(:post, created_at: @zone.local(2026, 12, 14, 9, 30))
            create(:post, created_at: @zone.local(2026, 12, 14, 11, 30))
            create(:post, created_at: @zone.local(2026, 12, 15, 10, 30))

            get_auth report_path("posts", format: :json, search: { period: "day", from: "2026-12-14", to: "2026-12-15" }), @user

            assert_response :success
            assert_equal([{ "date" => "2026-12-15", "posts" => 1 }, { "date" => "2026-12-14", "posts" => 2 }], response.parsed_body)
          end

          should "include posts from the current day in UTC when it's still the day before for the user" do
            travel_to(Time.utc(2026, 3, 21, 1)) do
              create(:post, created_at: Time.utc(2026, 3, 21, 0, 30))

              get_auth report_path("posts", format: :json, search: { period: "day" }), @user
              assert_response :success
              assert_equal({ "date" => "2026-03-20", "posts" => 1 }, response.parsed_body.first)
            end
          end

          should "count posts from neighboring hours separately in hourly reports" do
            create(:post, created_at: Time.utc(2026, 11, 1, 6, 30)) # 1:30 EST
            create(:post, created_at: Time.utc(2026, 11, 1, 7, 30)) # 2:30 EST

            get_auth report_path("posts", format: :json, search: { period: "hour", from: "2026-10-31", to: "2026-11-02" }), @user
            assert_response :success
            assert_equal([1, 1], response.parsed_body.pluck("posts").select(&:positive?))
          end
        end

        should "only offer time zones in the settings that the database knows" do
          # Reports convert times to the user's time zone in SQL, and Postgres has its own list of time zones.
          zones = ActiveSupport::TimeZone.all.map { |zone| zone.tzinfo.name }
          database_zones = ApplicationRecord.connection.select_values("SELECT name FROM pg_timezone_names")

          assert_equal([], zones - database_zones)
        end

        context "for a user whose time zone is an IANA name" do
          # Requests set Time.zone to the user's time zone.
          teardown { Time.zone = nil } # rubocop:disable Rails/TimeZoneAssignment

          setup do
            @user.update!(time_zone: "America/New_York")
            @zone = Time.find_zone!("America/New_York")
          end

          should "group days in the user's time zone after it's changed through the API" do
            create(:post, created_at: Time.utc(2026, 11, 20, 20, 0)) # 2026-11-21 01:30 in India

            put_auth user_path(@user, format: :json), @user, params: { user: { time_zone: "Asia/Kolkata" }}
            assert_response 204

            get_auth report_path("posts", format: :json, search: { period: "day", from: "2026-11-20", to: "2026-11-21" }), @user
            assert_response :success
            assert_equal([{ "date" => "2026-11-21", "posts" => 1 }, { "date" => "2026-11-20", "posts" => 0 }], response.parsed_body)
          end

          should "count the same posts in reports, popular posts, and date: searches when daylight saving time starts" do
            create(:post, created_at: @zone.local(2026, 3, 7, 23, 30))
            first = create(:post, created_at: @zone.local(2026, 3, 8, 0, 30), score: 2)
            last = create(:post, created_at: @zone.local(2026, 3, 8, 23, 30), score: 1)
            create(:post, created_at: @zone.local(2026, 3, 9, 0, 0))

            get_auth report_path("posts", format: :json, search: { period: "day", from: "2026-03-07", to: "2026-03-09" }), @user
            assert_equal([["2026-03-09", 1], ["2026-03-08", 2], ["2026-03-07", 1]], response.parsed_body.pluck("date", "posts"))

            get_auth report_path("posts", format: :json, search: { from: "2026-03-08", to: "2026-03-08" }), @user
            assert_equal([2], response.parsed_body.pluck("posts"))

            get_auth popular_explore_posts_path(format: :json, date: "2026-03-08"), @user
            assert_equal([first.id, last.id], response.parsed_body.pluck("id"))

            get_auth posts_path(format: :json, tags: "date:2026-03-08"), @user
            assert_equal([last.id, first.id], response.parsed_body.pluck("id"))
          end

          should "count the same posts in reports, popular posts, and date: searches when daylight saving time ends" do
            create(:post, created_at: @zone.local(2026, 10, 31, 23, 30))
            first = create(:post, created_at: @zone.local(2026, 11, 1, 0, 30), score: 2)
            last = create(:post, created_at: @zone.local(2026, 11, 1, 23, 30), score: 1)
            create(:post, created_at: @zone.local(2026, 11, 2, 0, 0))

            get_auth report_path("posts", format: :json, search: { period: "day", from: "2026-10-31", to: "2026-11-02" }), @user
            assert_equal([["2026-11-02", 1], ["2026-11-01", 2], ["2026-10-31", 1]], response.parsed_body.pluck("date", "posts"))

            get_auth report_path("posts", format: :json, search: { from: "2026-11-01", to: "2026-11-01" }), @user
            assert_equal([2], response.parsed_body.pluck("posts"))

            get_auth popular_explore_posts_path(format: :json, date: "2026-11-01"), @user
            assert_equal([first.id, last.id], response.parsed_body.pluck("id"))

            get_auth posts_path(format: :json, tags: "date:2026-11-01"), @user
            assert_equal([last.id, first.id], response.parsed_body.pluck("id"))
          end
        end

        context "for posts in May 2026" do
          setup do
            @dates = { from: "2026-05-01", to: "2026-05-31" }
          end

          should "count deleted posts when searching for a tag" do
            create(:post, tag_string: "touhou", created_at: Time.utc(2026, 5, 9, 12))
            create_list(:post, 2, tag_string: "touhou", is_deleted: true, created_at: Time.utc(2026, 5, 9, 12))
            create(:post, created_at: Time.utc(2026, 5, 9, 12))

            get_auth report_path("posts", format: :json, search: { **@dates, tags: "touhou" }), @user
            assert_response :success
            assert_equal([{ "posts" => 3 }], response.parsed_body)

            get_auth report_path("posts", format: :json, search: { **@dates, tags: "touhou", group: "is_deleted" }), @user
            assert_response :success
            assert_equal([{ "is_deleted" => true, "posts" => 2 }, { "is_deleted" => false, "posts" => 1 }], response.parsed_body)
          end

          should "count a post with several comments or disapprovals once" do
            post = create(:pending_post, uploader: @user, created_at: Time.utc(2026, 5, 9, 12))
            create_list(:comment, 3, post: post)
            create_list(:post_disapproval, 2, post: post)

            get_auth report_path("posts", format: :json, search: { **@dates, tags: "comment_count:>2" }), @user
            assert_response :success
            assert_equal([{ "posts" => 1 }], response.parsed_body)

            get_auth report_path("posts", format: :json, search: { **@dates, tags: "comment_count:>2", period: "month", group: "uploader" }), @user
            assert_response :success
            assert_equal([{ "date" => "2026-05-01", @user.pretty_name => 1 }], response.parsed_body)

            get_auth report_path("posts", format: :json, search: { **@dates, tags: "order:disapprovals" }), @user
            assert_response :success
            assert_equal([{ "posts" => 1 }], response.parsed_body)

            get_auth report_path("posts", format: :json, search: { **@dates, tags: "order:disapprovals", period: "month", group: "uploader" }), @user
            assert_response :success
            assert_equal([{ "date" => "2026-05-01", @user.pretty_name => 1 }], response.parsed_body)
          end

          should "name each column when showing several columns by date and group" do
            create_list(:post, 2, uploader: @user, created_at: Time.utc(2026, 5, 9, 12))
            create(:post, uploader: create(:gold_user), created_at: Time.utc(2026, 5, 9, 12))
            create(:post, uploader: create(:gold_user), created_at: Time.utc(2026, 5, 9, 12))

            get_auth report_path("posts", format: :json, search: { **@dates, columns: "posts uploaders", period: "month", group: "uploader.level" }), @user
            assert_response :success
            assert_equal([{ "date" => "2026-05-01", "Member_posts" => 2, "Member_uploaders" => 1, "Gold_posts" => 2, "Gold_uploaders" => 2 }], response.parsed_body)
          end
        end
      end

      context "post approvals report" do
        should "count the approvals and approvers" do
          create(:post_approval)
          get_auth report_path("post_approvals", format: :json, search: { columns: "approvals approvers" }), @user

          assert_response :success
          assert_equal([{ "approvals" => 1, "approvers" => 1 }], response.parsed_body)
        end
      end

      context "post appeals report" do
        should "count the appeals and appealers" do
          create(:post_appeal)
          get_auth report_path("post_appeals", format: :json, search: { columns: "appeals appealers" }), @user

          assert_response :success
          assert_equal([{ "appeals" => 1, "appealers" => 1 }], response.parsed_body)
        end
      end

      context "post flags report" do
        should "count the flags" do
          create(:post_flag)
          get_auth report_path("post_flags", format: :json, search: { columns: "flags" }), @user

          assert_response :success
          assert_equal([{ "flags" => 1 }], response.parsed_body)
        end
      end

      context "post replacements report" do
        should "count the replacements and replacers" do
          create(:post_replacement)
          get_auth report_path("post_replacements", format: :json, search: { columns: "replacements replacers" }), @user

          assert_response :success
          assert_equal([{ "replacements" => 1, "replacers" => 1 }], response.parsed_body)
        end
      end

      context "post votes report" do
        should "count the votes and posts" do
          create(:post_vote, user: @user)
          get_auth report_path("post_votes", format: :json, search: { columns: "votes posts" }), @user

          assert_response :success
          assert_equal([{ "votes" => 1, "posts" => 1 }], response.parsed_body)
        end

        should "count the voters" do
          create(:post_vote, user: @user)
          get_auth report_path("post_votes", format: :json, search: { columns: "voters" }), @user

          assert_response :success
          assert_equal([{ "voters" => 1 }], response.parsed_body)
        end
      end

      context "media assets report" do
        should "count the assets and size" do
          create(:media_asset)
          get_auth report_path("media_assets", format: :json, search: { columns: "assets size" }), @user

          assert_response :success
          assert_equal([{ "assets" => 1, "size" => 1_000_000 }], response.parsed_body)
        end

        should "show the total duration" do
          create(:media_asset, duration: 10)
          create(:media_asset, duration: 20)
          get_auth report_path("media_assets", format: :json, search: { columns: "duration" }), @user

          assert_response :success
          assert_equal([{ "duration" => 30.0 }], response.parsed_body)
        end

        should "choose the top groups by the selected column without a period" do
          create(:media_asset, file_ext: "jpg", file_size: 100)
          create(:media_asset, file_ext: "jpg", file_size: 100)
          create(:media_asset, file_ext: "mp4", file_size: 5000)

          get_auth report_path("media_assets", format: :json, search: { group: "file_ext", columns: "size", group_limit: 1 }), @user
          assert_response :success
          assert_equal([{ "file_ext" => "mp4", "size" => 5000 }], response.parsed_body)
        end
      end

      context "pools report" do
        should "count the pools" do
          as(create(:user)) { create(:pool) }
          get_auth report_path("pools", format: :json, search: { columns: "pools" }), @user

          assert_response :success
          assert_equal([{ "pools" => 1 }], response.parsed_body)
        end
      end

      context "comments report" do
        should "count the comments and commenters" do
          as(create(:user)) { create(:comment) }
          get_auth report_path("comments", format: :json, search: { columns: "comments commenters" }), @user

          assert_response :success
          assert_equal([{ "comments" => 1, "commenters" => 1 }], response.parsed_body)
        end
      end

      context "comment votes report" do
        should "count the votes and comments" do
          as(create(:user)) { create(:comment_vote, user: @user) }
          get_auth report_path("comment_votes", format: :json, search: { columns: "votes comments" }), @user

          assert_response :success
          assert_equal([{ "votes" => 1, "comments" => 1 }], response.parsed_body)
        end

        should "count the voters" do
          create(:comment_vote, user: @user)
          get_auth report_path("comment_votes", format: :json, search: { columns: "voters" }), @user

          assert_response :success
          assert_equal([{ "voters" => 1 }], response.parsed_body)
        end
      end

      context "forum posts report" do
        should "count the forum posts and posters" do
          as(create(:user)) { create(:forum_post) }
          get_auth report_path("forum_posts", format: :json, search: { columns: "forum_posts posters" }), @user

          assert_response :success
          assert_equal([{ "forum_posts" => 1, "posters" => 1 }], response.parsed_body)
        end
      end

      context "bulk update requests report" do
        should "count the requests and requestors" do
          create(:bulk_update_request)
          get_auth report_path("bulk_update_requests", format: :json, search: { columns: "requests requestors" }), @user

          assert_response :success
          assert_equal([{ "requests" => 1, "requestors" => 1 }], response.parsed_body)
        end
      end

      context "tag aliases report" do
        should "count the aliases" do
          create(:tag_alias)
          get_auth report_path("tag_aliases", format: :json, search: { columns: "aliases" }), @user

          assert_response :success
          assert_equal([{ "aliases" => 1 }], response.parsed_body)
        end
      end

      context "artist versions report" do
        should "count the artist edits, artists, and editors" do
          as(@user) { create(:artist) }
          get_auth report_path("artist_versions", format: :json, search: { columns: "artist_edits artists editors" }), @user

          assert_response :success
          assert_equal([{ "artist_edits" => 1, "artists" => 1, "editors" => 1 }], response.parsed_body)
        end
      end

      context "artist commentary versions report" do
        should "count the commentary edits and editors" do
          as(@user) { create(:artist_commentary) }
          get_auth report_path("artist_commentary_versions", format: :json, search: { columns: "commentary_edits editors" }), @user

          assert_response :success
          assert_equal([{ "commentary_edits" => 1, "editors" => 1 }], response.parsed_body)
        end
      end

      context "note versions report" do
        should "count the note edits, posts, and editors" do
          as(create(:user)) { create(:note) }
          get_auth report_path("note_versions", format: :json, search: { columns: "note_edits posts editors" }), @user

          assert_response :success
          assert_equal([{ "note_edits" => 1, "posts" => 1, "editors" => 1 }], response.parsed_body)
        end
      end

      context "wiki page versions report" do
        should "count the wiki edits and editors" do
          as(@user) { create(:wiki_page) }
          get_auth report_path("wiki_page_versions", format: :json, search: { columns: "wiki_edits editors" }), @user

          assert_response :success
          assert_equal([{ "wiki_edits" => 1, "editors" => 1 }], response.parsed_body)
        end
      end

      context "mod actions report" do
        should "count the mod actions and creators" do
          create(:mod_action)
          get_auth report_path("mod_actions", format: :json, search: { columns: "mod_actions creators" }), @user

          assert_response :success
          assert_equal([{ "mod_actions" => 1, "creators" => 1 }], response.parsed_body)
        end
      end

      context "bans report" do
        should "count the bans and banners" do
          create(:ban)
          get_auth report_path("bans", format: :json, search: { columns: "bans banners" }), @user

          assert_response :success
          assert_equal([{ "bans" => 1, "banners" => 1 }], response.parsed_body)
        end
      end

      context "visibility" do
        should "not count mod-only mod actions for non-moderators" do
          create(:mod_action, category: "email_address_update", description: "secret@example.com")

          get_auth report_path("mod_actions", format: :json, search: { category: "email_address_update", description_like: "*secret*" }), @user
          assert_response :success
          assert_equal([0], response.parsed_body.pluck("mod_actions"))

          get_auth report_path("mod_actions", format: :json, search: { category: "email_address_update", description_like: "*secret*" }), create(:moderator_user)
          assert_response :success
          assert_equal([1], response.parsed_body.pluck("mod_actions"))
        end

        should "not count private post votes" do
          vote = create(:post_vote, score: -1)

          get_auth report_path("post_votes", format: :json, search: { user_id: vote.user_id, post_id: vote.post_id, score: -1 }), @user
          assert_response :success
          assert_equal([0], response.parsed_body.pluck("votes"))
        end

        should "not count other users' comment votes" do
          as(create(:user)) { create(:comment_vote) }

          get_auth report_path("comment_votes", format: :json), @user
          assert_response :success
          assert_equal([0], response.parsed_body.pluck("votes"))
        end

        should "not count forum posts in restricted topics" do
          as(create(:user)) { create(:forum_post, topic: create(:mod_up_forum_topic), body: "secret") }

          get_auth report_path("forum_posts", format: :json, search: { body_matches: "secret" }), @user
          assert_response :success
          assert_equal([0], response.parsed_body.pluck("forum_posts"))
        end

        should "not reveal the creator of deleted comments when grouping by creator" do
          author = create(:user)
          comment = create(:comment, creator: author, is_deleted: true)

          get_auth report_path("comments", format: :json, search: { id: comment.id, group: "creator" }), @user
          assert_response :success
          assert_equal([], response.parsed_body)

          get_auth report_path("comments", format: :json, search: { id: comment.id, group: "creator", period: "day" }), @user
          assert_response :success
          assert_equal([], response.parsed_body)

          get_auth report_path("comments", format: :json, search: { id: comment.id, group: "creator" }), author
          assert_response :success
          assert_equal([author.pretty_name], response.parsed_body.pluck("creator"))

          get_auth report_path("comments", format: :json, search: { id: comment.id, group: "creator" }), create(:moderator_user)
          assert_response :success
          assert_equal([author.pretty_name], response.parsed_body.pluck("creator"))
        end

        should "not count deleted comments by other users in the commenters column" do
          author1 = create(:user)
          author2 = create(:user)
          deleted1 = create(:comment, creator: author1, is_deleted: true)
          deleted2 = create(:comment, creator: author2, is_deleted: true)

          get_auth report_path("comments", format: :json, search: { id: "#{deleted1.id},#{deleted2.id}", columns: "commenters" }), @user
          assert_response :success
          assert_equal([0], response.parsed_body.pluck("commenters"))

          get_auth report_path("comments", format: :json, search: { id: "#{deleted1.id},#{deleted2.id}", columns: "commenters" }), author1
          assert_response :success
          assert_equal([1], response.parsed_body.pluck("commenters"))

          get_auth report_path("comments", format: :json, search: { id: "#{deleted1.id},#{deleted2.id}", columns: "commenters" }), create(:moderator_user)
          assert_response :success
          assert_equal([2], response.parsed_body.pluck("commenters"))
        end

        should "not reveal hidden attributes of deleted comments when grouping by them" do
          comment = create(:comment, is_deleted: true, is_sticky: true, do_not_bump_post: true)

          get_auth report_path("comments", format: :json, search: { id: comment.id, group: "is_sticky" }), @user
          assert_response :success
          assert_equal([], response.parsed_body)

          get_auth report_path("comments", format: :json, search: { id: comment.id, group: "do_not_bump_post" }), @user
          assert_response :success
          assert_equal([], response.parsed_body)

          get_auth report_path("comments", format: :json, search: { id: comment.id, group: "is_sticky" }), create(:moderator_user)
          assert_response :success
          assert_equal([true], response.parsed_body.pluck("is_sticky"))
        end

        should "not let members compare flaggers in the post flags report" do
          flagger = create(:user)
          flag1 = create(:post_flag, creator: flagger)
          flag2 = create(:post_flag, creator: flagger)
          own_flag = create(:post_flag, creator: @user)

          get_auth report_path("post_flags", format: :json, search: { id: "#{flag1.id},#{flag2.id}", columns: "flaggers" }), @user
          assert_response :success
          assert_equal([0], response.parsed_body.pluck("flaggers"))

          get_auth report_path("post_flags", format: :json, search: { id: "#{own_flag.id},#{flag1.id}", columns: "flaggers" }), @user
          assert_response :success
          assert_equal([1], response.parsed_body.pluck("flaggers"))

          get_auth report_path("post_flags", format: :json, search: { id: "#{flag1.id},#{flag2.id}", columns: "flags" }), @user
          assert_response :success
          assert_equal([2], response.parsed_body.pluck("flags"))
        end

        should "not let moderators compare flaggers on their own uploads in the post flags report" do
          mod = create(:moderator_user)
          flagger = create(:user)
          other_flagger = create(:user)
          own_post = create(:post, uploader: mod)
          other_post = create(:post)
          flag_on_own_post = create(:post_flag, post: own_post, creator: flagger)
          flag_on_other_post = create(:post_flag, post: other_post, creator: other_flagger)

          get_auth report_path("post_flags", format: :json, search: { id: "#{flag_on_own_post.id},#{flag_on_other_post.id}", columns: "flaggers" }), mod
          assert_response :success
          assert_equal([1], response.parsed_body.pluck("flaggers"))

          get_auth report_path("post_flags", format: :json, search: { id: flag_on_own_post.id, columns: "flaggers" }), mod
          assert_response :success
          assert_equal([0], response.parsed_body.pluck("flaggers"))
        end
      end

      context "users report" do
        should "count the users" do
          user = create(:user)
          get_auth report_path("users", format: :json, search: { columns: "users", name: user.name }), @user

          assert_response :success
          assert_equal([{ "users" => 1 }], response.parsed_body)
        end
      end

      context "unknown report" do
        should "return a 404 error" do
          get_auth report_path("unknown"), @user

          assert_response 404
        end
      end
    end
  end
end
