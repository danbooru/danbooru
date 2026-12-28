require "test_helper"

class BigqueryExportServiceTest < ActiveSupport::TestCase
  context "BigqueryExportService: " do
    context "the models method" do
      should "not export private tables" do
        assert_not_includes(BigqueryExportService.models, IpGeolocation)
        assert_not_includes(BigqueryExportService.models, BackgroundJob)
        assert_not_includes(BigqueryExportService.models, GoodJob::ConcurrencyClaim)
      end
    end

    context "the records method" do
      should "not include IP geolocation data for anonymous users" do
        IpGeolocation.create!(ip_addr: "1.2.3.4", is_proxy: false, latitude: 1.0, longitude: 2.0, city: "Paris")

        assert_equal(0, IpGeolocation.visible(User.anonymous).count)
        assert_equal(0, BigqueryExportService.new(IpGeolocation).records.count)
        assert_equal(1, IpGeolocation.visible(create(:moderator_user)).count)
      end
    end

    context "the dump_records! method" do
      should "write the records visible to anonymous users as gzipped JSON lines" do
        public_groups = create_list(:favorite_group, 2, is_public: true)
        create(:private_favorite_group)

        file = BigqueryExportService.new(FavoriteGroup, credentials: nil).dump_records!
        records = Zlib::GzipReader.open(file.path) { |gzip| gzip.readlines.map { |line| JSON.parse(line) } }

        assert_equal(public_groups.map(&:id), records.pluck("id"))
        assert_equal(public_groups.map(&:name), records.pluck("name"))
      ensure
        file&.close
      end

      should "write times in UTC" do
        create(:tag, created_at: Time.utc(2026, 1, 15, 12, 30, 45.678r))

        file = BigqueryExportService.new(Tag, credentials: nil).dump_records!
        record = JSON.parse(Zlib::GzipReader.open(file.path, &:read))

        assert_equal("2026-01-15T12:30:45.678Z", record["created_at"])
      ensure
        file&.close
      end

      should "leave out attributes that anonymous users can't see" do
        flag = create(:post_flag)
        file = as(create(:moderator_user)) { BigqueryExportService.new(PostFlag, credentials: nil).dump_records! }
        record = JSON.parse(Zlib::GzipReader.open(file.path, &:read))

        assert_equal(flag.id, record["id"])
        assert_not_includes(record.keys, "creator_id")
      ensure
        file&.close
      end

      should "include the media assets of posts, except the md5s of banned posts" do
        visible = create(:post)
        hidden = create(:post, is_banned: true)

        file = BigqueryExportService.new(Post, credentials: nil).dump_records!
        records = Zlib::GzipReader.open(file.path) { |gzip| gzip.readlines.map { |line| JSON.parse(line) } }.index_by { it["id"] }

        assert_equal(visible.media_asset.id, records[visible.id]["media_asset"]["id"])
        assert_equal(visible.md5, records[visible.id]["media_asset"]["md5"])
        assert_equal(hidden.media_asset.id, records[hidden.id]["media_asset"]["id"])
        assert_not_includes(records[hidden.id]["media_asset"].keys, "md5")
      ensure
        file&.close
      end

      should "leave out the md5s of post replacements on banned posts" do
        visible = create(:post_replacement)
        hidden = create(:post_replacement, post: create(:post, is_banned: true))

        file = BigqueryExportService.new(PostReplacement, credentials: nil).dump_records!
        records = Zlib::GzipReader.open(file.path) { |gzip| gzip.readlines.map { |line| JSON.parse(line) } }.index_by { it["id"] }

        assert_equal([visible.md5, visible.old_md5], records[visible.id].values_at("md5", "old_md5"))
        assert_not_includes(records[hidden.id].keys, "md5")
        assert_not_includes(records[hidden.id].keys, "old_md5")
      ensure
        file&.close
      end
    end

    context "the export! method" do
      should "do nothing when Google Cloud credentials aren't configured" do
        Danbooru.config.stubs(:google_cloud_credentials).returns(nil)
        create(:tag)

        assert_equal(false, BigqueryExportService.new(Tag).enabled?)
        assert_nil(BigqueryExportService.new(Tag).export!)
      end
    end

    context "#async_export_all! method" do
      should "export all tables to BigQuery" do
        @post = create(:post, tag_string: "tagme")
        @bigquery = BigqueryExportService.new(dataset_name: "testbooru_export")
        skip unless @bigquery.enabled?

        BigqueryExportService.async_export_all!(dataset_name: "testbooru_export")
        perform_enqueued_jobs(only: BigqueryExportAllJob)

        assert_equal(1, @bigquery.dataset.table("posts").rows_count)
        assert_equal(1, @bigquery.dataset.table("tags").rows_count)
      end
    end
  end
end
