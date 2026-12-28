# frozen_string_literal: true

require "google/cloud/bigquery"
require "google/cloud/storage"

# Perform a daily database dump to BigQuery and to Google Cloud Storage. This
# contains all data visible to anonymous users.
#
# The database dumps are publicly accessible. The BigQuery data is at
# `danbooru1.danbooru_public.{table}`. The Google Cloud Storage data is at
# `gs://danbooru_public/data/{table}.json`. The storage bucket contains the data
# in newline-delimited JSON format.
#
# @see DanbooruMaintenance#daily
# @see https://console.cloud.google.com/storage/browser/danbooru_public
# @see https://console.cloud.google.com/bigquery?d=danbooru_public&p=danbooru1&t=posts&page=table
# @see https://cloud.google.com/bigquery/docs
# @see https://cloud.google.com/storage/docs
# @see https://en.wikipedia.org/wiki/JSON_streaming#Line-delimited_JSON
class BigqueryExportService
  extend Memoist

  attr_reader :model, :dataset_name, :credentials

  # Prepare to dump a table. Call {#export!} to dump it.
  # @rbs model: singleton(ApplicationRecord)? -- the database table to dump
  # @rbs dataset_name: String -- the BigQuery dataset name
  # @rbs credentials: String -- the Google Cloud credentials (in JSON format)
  def initialize(model = nil, dataset_name: "danbooru_public", credentials: default_credentials)
    @model = model
    @dataset_name = dataset_name
    @credentials = credentials
  end

  # Start a background job for each table to export it to BigQuery.
  def self.async_export_all!(**options)
    models.each do |model|
      BigqueryExportJob.perform_later(model: model, **options)
    end
  end

  # The list of database tables to dump. This is an allow list so that new tables aren't made public by accident. Only
  # add tables here if their contents are safe to publish.
  def self.models
    [
      Artist,
      ArtistCommentary,
      ArtistURL,
      Ban,
      BulkUpdateRequest,
      Comment,
      DtextLink,
      FavoriteGroup,
      ForumPost,
      ForumPostVote,
      ForumTopic,
      MediaMetadata,
      ModAction,
      Note,
      Pool,
      PostAppeal,
      PostApproval,
      PostDisapproval,
      PostFlag,
      PostReplacement,
      Reaction,
      Tag,
      TagAlias,
      TagImplication,
      TagVersion,
      User,
      UserFeedback,
      WikiPage,
    ]
  end

  def enabled?
    credentials.present?
  end

  # Dump the table to Cloud Storage and BigQuery.
  def export!
    return unless enabled? && records.any?

    file = dump_records!
    upload_to_bigquery!(file)
  ensure
    file&.close
  end

  # Dump the table's records to a gzipped, newline-delimited JSON tempfile.
  def dump_records!(file = Danbooru::Tempfile.new("danbooru-export-dump-#{model.name}-", binmode: true))
    gzip = Zlib::GzipWriter.new(file)

    CurrentUser.scoped(User.anonymous) do
      # Formatting times in UTC is faster than in other time zones.
      Time.use_zone("UTC") do
        records.find_each(batch_size: 5_000) do |record|
          # Faster than `record.to_json`, which copies the whole hash before encoding it.
          gzip.puts(ActiveSupport::JSON.encode(record.serializable_hash))
        end
      end
    end

    gzip.finish
    file.fsync
    file
  end

  # Upload the JSON dump to Cloud Storage, then load it into BigQuery.
  def upload_to_bigquery!(file)
    table_name = model.model_name.collection
    gsfilename = "data/#{table_name}.json"

    gsfile = bucket.create_file(file.path, gsfilename, content_encoding: "gzip")
    job = dataset.load_job(table_name, gsfile, format: "json", autodetect: true, create: "needed", write: "truncate")

    job.wait_until_done!
    if job.failed?
      raise "BigQuery load of #{table_name} failed (reason: #{job.error["reason"]}, job: #{job.job_id})"
    end

    job
  end

  # The list of records to dump.
  def records
    records = model.visible(User.anonymous)
    records = records.preload(:post) if model == PostReplacement # PostReplacementPolicy hides the md5s of posts the user can't see.
    records = records.preload(:media_asset) if model == Post
    records
  end

  # Find or create the BigQuery dataset.
  def dataset
    bigquery.dataset(dataset_name) || bigquery.create_dataset(dataset_name)
  end

  # Find or create the Google Storage bucket.
  def bucket
    storage.bucket(dataset_name, user_project: true) || storage.create_bucket(dataset_name, acl: "public", default_acl: "public", storage_class: "standard", location: "us-east1", requester_pays: true, user_project: true)
  end

  # The BigQuery API client.
  def bigquery
    Google::Cloud::Bigquery.new(credentials: credentials)
  end

  # The Cloud Storage API client.
  def storage
    Google::Cloud::Storage.new(credentials: credentials)
  end

  def default_credentials
    return nil unless Danbooru.config.google_cloud_credentials.present?
    JSON.parse(Danbooru.config.google_cloud_credentials)
  end

  memoize :dataset, :bucket, :bigquery, :storage, :default_credentials
end
