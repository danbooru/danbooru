require "test_helper"

class IqdbClientTest < ActiveSupport::TestCase
  context "IqdbClient" do
    setup do
      @iqdb = IqdbClient.new(iqdb_url: "http://localhost:5588")
    end

    context "#enabled?" do
      should "be true when the IQDB URL is set" do
        assert_equal(true, @iqdb.enabled?)
      end

      should "be false when the IQDB URL isn't set" do
        assert_equal(false, IqdbClient.new(iqdb_url: "").enabled?)
        assert_equal(false, IqdbClient.new.enabled?)
      end
    end

    context "#search" do
      should "return the matching posts, best match first" do
        post1 = create(:post)
        post2 = create(:post)
        stub_request(:post, %r{localhost:5588/query}).to_return_json(body: [{ post_id: post1.id, score: 80.0 }, { post_id: post2.id, score: 90.0 }])

        results = @iqdb.search(hash: "abc")

        assert_equal([post2.id, post1.id], results.pluck(:post_id))
        assert_equal([post2, post1], results.pluck(:post))
        assert_equal([81.0, 64.0], results.pluck(:score).map { it.round(2) })
      end

      should "skip matches for posts that don't exist" do
        post = create(:post)
        stub_request(:post, %r{localhost:5588/query}).to_return_json(body: [{ post_id: post.id, score: 90.0 }, { post_id: post.id + 1_000_000, score: 95.0 }])

        results = @iqdb.search(hash: "abc")

        assert_equal([post.id], results.pluck(:post_id))
      end

      should "search by file" do
        post = create(:post)
        stub_request(:post, %r{localhost:5588/query}).to_return_json(body: [{ post_id: post.id, score: 90.0 }])

        file = Rack::Test::UploadedFile.new("test/files/jpg/test.jpg")
        results = @iqdb.search(file: file)

        assert_equal([post.id], results.pluck(:post_id))
      end

      should "return nothing when there's nothing to search for" do
        assert_equal([], @iqdb.search)
        assert_not_requested(:post, %r{localhost:5588/query})
      end

      should "return nothing when IQDB is disabled" do
        assert_equal([], IqdbClient.new.search(hash: "abc"))
        assert_not_requested(:any, /./)
      end

      should "raise an error when IQDB rejects the request" do
        stub_request(:post, %r{localhost:5588/query}).to_return_json(status: 500, body: { exception: "iqdb::param_error", message: "Invalid hash (hash=abc)" })

        error = assert_raises(IqdbClient::Error) { @iqdb.search(hash: "abc") }
        assert_equal("IQDB error: Invalid hash (hash=abc)", error.message)
        assert_not_kind_of(IqdbClient::UnavailableError, error)
      end

      should "raise an unavailable error when IQDB fails on its own" do
        stub_request(:post, %r{localhost:5588/query}).to_return_json(status: 500, body: { exception: "std::runtime_error", message: "database disk image is malformed" })

        error = assert_raises(IqdbClient::UnavailableError) { @iqdb.search(hash: "abc") }
        assert_equal("IQDB is unavailable. Try again later.", error.message)
      end

      should "raise an error when IQDB can't be reached" do
        stub_request(:post, %r{localhost:5588/query}).to_raise(HTTP::ConnectionError)

        error = assert_raises(IqdbClient::Error) { @iqdb.search(hash: "abc") }
        assert_equal("IQDB is unavailable. Try again later.", error.message)
      end
    end

    context "#add_post" do
      should "upload the post's thumbnail to IQDB" do
        post = create(:post_with_file, filename: "jpg/test.jpg")
        stub_request(:post, "http://localhost:5588/images/#{post.id}").to_return_json(body: {})

        @iqdb.add_post(post)

        assert_requested(:post, "http://localhost:5588/images/#{post.id}") { |request| request.body.include?(%{name="file"}) }
      end

      should "do nothing when IQDB is disabled" do
        post = create(:post_with_file, filename: "jpg/test.jpg")

        IqdbClient.new.add_post(post)

        assert_not_requested(:any, /./)
      end
    end

    context "#remove" do
      should "remove the post from IQDB" do
        stub_request(:delete, "http://localhost:5588/images/1234").to_return_json(body: {})

        @iqdb.remove(1234)

        assert_requested(:delete, "http://localhost:5588/images/1234")
      end
    end
  end
end
