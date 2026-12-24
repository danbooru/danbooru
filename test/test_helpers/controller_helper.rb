module ControllerHelper
  # A custom Shoulda matcher that tests that a controller's index endpoint returns the expected items for a given search.
  # See https://thoughtbot.com/blog/shoulda-matchers.
  #
  # Usage:
  #
  #   subject { CommentsController }
  #   setup do
  #     @user = create(:user)
  #     @comment = create(:comment, creator: @user, body: "blah")
  #   end
  #
  #   # Static search params.
  #   should respond_to_search(body_matches: "blah").with { [@comment] }
  #
  #   # Dynamic search params from test instance variables.
  #   should respond_to_search(creator_id: -> { @user.id }).with { [@comment] }
  #
  #   # Add non-search query params.
  #   should respond_to_search(body_matches: "blah").params(group_by: "comment").with { [@comment] }
  #
  #   # Set the user making the request.
  #   should respond_to_search(body_matches: "blah").as_user { @user }.with { [@comment] }
  #
  # @rbs search_params: Hash[untyped, untyped] -- The params to use for the search (e.g. `respond_to_search(body:
  #   "blah")` -> `search[body]=blah`).
  # @rbs return: RespondToSearchMatcher -- A Shoulda matcher that tests that the controller returns the expected items
  #   for the given search.
  def respond_to_search(search_params = {})
    RespondToSearchMatcher.new(search_params)
  end

  # Assert that the last request was counted against the given rate limit. This works even though rate limits are
  # disabled in tests by default, because the limit is still returned in the `X-Rate-Limit` header.
  #
  # Usage:
  #
  #   post_auth comments_path, @user, params: { comment: { post_id: @post.id, body: "blah" }}
  #   assert_rate_limit("comments:create", per_minute: 0.5, burst: 2)
  #
  # @rbs action: String -- The name of the rate limit. Requests with the same name share the same limit.
  # @rbs per_minute: Numeric -- The number of requests allowed per minute.
  # @rbs burst: Integer -- The number of requests allowed at once before the per-minute limit applies.
  def assert_rate_limit(action, per_minute:, burst:)
    assert_not_nil(response.headers["X-Rate-Limit"], "Expected a rate limit, but the response (status #{response.status}) had none")
    limit = JSON.parse(response.headers["X-Rate-Limit"])

    assert_equal(action, limit["action"])
    assert_in_delta(per_minute, limit["rate"] * 60, 0.001)
    assert_equal(burst, limit["burst"])
  end

  class RespondToSearchMatcher
    attr_accessor :params, :expected_block, :current_user_block

    # @rbs search_params: Hash[untyped, untyped] -- The params to use for the search (e.g. `respond_to_search(body:
    #   "blah")` -> `search[body]=blah`).
    def initialize(search_params)
      @params = { search: search_params }.compact_blank
      @expected_block = nil
      @current_user_block = proc { User.anonymous }
    end

    # A description of the test, used as the name of the test case.
    def description #: String
      caller = caller_locations(2..2).first # Shoulda::Context::Context#should -> actual caller
      description = "respond to a search"
      description += " for #{@params.inspect}" if @params.present?
      description += " (#{File.basename(caller.path)}:#{caller.lineno})"
      description
    end

    # Called by Shoulda to perform the test.
    # @rbs subject: Class -- The controller class being tested (e.g. `CommentsController`).
    def matches?(subject)
      params = @params
      expected_block = @expected_block
      current_user_block = @current_user_block

      raise ArgumentError, "respond_to_search(...).with { [...] } must be called to set the expected return value" unless expected_block.present?

      # This code is executed with `self` set to `test_case` so that we have access to the instance variables defined by
      # the `setup` block of the test. Inside this block, `@foo` means the test case's `@foo`, not our `@foo`.
      @test_case.instance_exec do
        current_user = instance_exec(&current_user_block)
        expected_items = Array(instance_exec(&expected_block))
        params = params.deep_transform_values do |value|
          value.is_a?(Proc) ? instance_exec(&value) : value
        end

        # calls e.g. "wiki_pages_path" if we're in WikiPagesControllerTest.
        index_url = send("#{subject.controller_path}_path", **params)
        get_auth index_url, current_user, as: :json

        assert_response :success
        assert_not_includes(expected_items.map(&:id), nil, "respond_to_search can't compare items without an ID")
        assert_equal(expected_items.map(&:id), response.parsed_body.pluck("id"))
      end
    end

    # @rbs **search_params: String -- Additional params for the search.
    # @rbs return: RespondToSearchMatcher -- A new matcher with the given search params.
    def search_params(**search_params)
      dup.tap { it.params = params.deep_merge(search: search_params) }
    end

    # @rbs **extra_params: String -- Additional top-level params for the search.
    # @rbs return: RespondToSearchMatcher -- A new matcher with the given extra params.
    def with_params(**extra_params)
      dup.tap { it.params = params.deep_merge(extra_params) }
    end

    # @rbs &block: () -> (ActiveRecord::Base | Array[ActiveRecord::Base]) -- A block that returns the items that are
    #   expected to be returned by the search (e.g. `respond_to_search(...).with { [@comment] }`).
    # @rbs return: RespondToSearchMatcher -- A new matcher with the given expected values.
    def with(&block)
      dup.tap { it.expected_block = block }
    end

    # @rbs &block: () -> User -- A block that returns the user performing the search (e.g.
    #   `respond_to_search(...).as_user { @user }`).
    # @rbs return: RespondToSearchMatcher -- A new matcher with the given user.
    def as_user(&block)
      dup.tap { it.current_user_block = block }
    end

    # Called by Shoulda just before the test is performed to set the context of the test case.
    def in_context(test_case)
      @test_case = test_case
    end
  end
end
