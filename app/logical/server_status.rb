# frozen_string_literal: true

# Returns status information about the running server, including software
# versions, basic load info, and Redis and Postgres info.
#
# @see StatusController
# @see https://danbooru.donmai.us/status
class ServerStatus
  extend Memoist
  include ActiveModel::Serializers::JSON
  include ActiveModel::Serializers::Xml

  attr_reader :request, :include_sensitive_info

  # @param request [ActionDispatch::Request] The current HTTP request.
  # @param include_sensitive_info [Boolean] If true, include sensitive server info, such as software versions or Postgres info.
  def initialize(request = nil, include_sensitive_info: false)
    @request = request
    @include_sensitive_info = include_sensitive_info
  end

  def serializable_hash(options = {})
    hash = {
      ip: request.remote_ip,
      headers: http_headers,
      instance: {
        environment: environment,
        rails_environment: Rails.env,
        container_name: container_name,
        worker_name: worker_name,
        container_uptime: container_uptime,
        instance_uptime: instance_uptime,
        worker_uptime: worker_uptime,
        requests_processed: requests_processed,
      },
      version: {
        docker_image_build_date: docker_image_build_date,
        danbooru_version: danbooru_version,
      },
      server: {
        node_name: node_name,
        node_uptime: node_uptime,
        loadavg: loadavg,
      },
      postgres: {
        up: postgres_up?,
        active_connections: postgres_active_connections,
        pending_migrations: pending_migrations,
        unknown_migrations: unknown_migrations,
      },
      redis: {
        up: redis_up?,
        used_memory: redis_used_memory,
      },
    }

    if include_sensitive_info
      hash.deep_merge!(
        version: {
          ruby_version: ruby_version,
          rails_version: rails_version,
          puma_version: puma_version,
          distro_version: distro_version,
          libvips_version: libvips_version,
          ffmpeg_version: ffmpeg_version,
          mkvmerge_version: mkvmerge_version,
          exiftool_version: exiftool_version,
          jemalloc_version: jemalloc_version,
          redis_version: redis_version,
          postgres_version: postgres_version,
        },
        server: {
          kernel_version: kernel_version,
        },
        postgres: {
          error: postgres_error,
          connection_stats: postgres_connection_stats,
        },
        redis: {
          info: redis_info,
        },
      )
    end

    hash
  end

  concerning :InfoMethods do
    extend Memoist

    def http_headers
      headers = request.headers.env.select { |key| key.starts_with?("HTTP_") }
      headers = headers.reject { |key, _value| key.match?(/\AHTTP_(FORWARDED|X_FORWARDED_.*|X_ORIGINAL_FORWARDED_FOR|X_REAL_IP|X_REQUEST_START|TRACEPARENT)\z/) } # Added by the proxies; they show internal addresses.
      headers = headers.transform_keys { |key| key.delete_prefix("HTTP_").tr("_", "-").startcase }
      headers = headers.except("Cookie") # Authorization is kept: it's the requester's own header, and the page isn't cached.
      headers = headers.transform_values { |v| v.encode("UTF-8", invalid: :replace, undef: :replace) }
      headers = headers.compact_blank
      headers
    end

    def hostname
      Socket.gethostname
    end

    def kubernetes?
      ENV["KUBERNETES_SERVICE_HOST"].present?
    end

    def docker?
      ENV["DOCKER"] == "true" || File.exist?("/.dockerenv")
    end

    def environment
      if kubernetes?
        "kubernetes"
      elsif docker?
        "docker"
      else
        "bare-metal"
      end
    end

    memoize def container_name
      if kubernetes?
        ENV["K8S_POD_NAME"]
      elsif docker?
        # Do a reverse DNS lookup on the container IP address to get the container name.
        docker_ip = Socket.ip_address_list.find(&:ipv4_private?)&.ip_address
        Resolv::DNS.new.getname(docker_ip).to_a[0..-2].map(&:to_s).join(".")
      end
    rescue Resolv::ResolvError
      nil
    end

    def node_name
      if kubernetes?
        ENV["K8S_NODE_NAME"]
      elsif docker?
        nil
      else
        hostname
      end
    end

    def worker_name
      "PID:#{Process.pid} TID:#{Thread.current.object_id}"
    end

    def node_uptime
      uptime = File.read("/proc/uptime").split[0].to_f.seconds
      Danbooru::Helpers.distance_of_time_in_words(uptime)
    end

    def container_uptime
      started_at = File.stat("/proc/1").mtime
      uptime = Time.zone.now - started_at
      Danbooru::Helpers.distance_of_time_in_words(uptime)
    end

    def instance_uptime
      started_at = File.stat("/proc/#{Process.ppid}").mtime
      uptime = Time.zone.now - started_at
      Danbooru::Helpers.distance_of_time_in_words(uptime)
    rescue Errno::ENOENT # The parent process is outside our PID namespace, e.g. when started by `docker exec`.
      nil
    end

    def worker_uptime
      started_at = File.stat("/proc/#{Process.pid}").mtime
      uptime = Time.zone.now - started_at
      Danbooru::Helpers.distance_of_time_in_words(uptime)
    end

    def requests_processed
      if Puma::Server.current.present?
        Puma::Server.current.requests_count
      end
    end

    def loadavg
      File.read("/proc/loadavg").chomp
    end

    def danbooru_version
      Rails.application.config.x.git_hash
    end

    # Images are built reproducibly, so the build date is the date of the commit the image was built from.
    def docker_image_build_date
      Rails.application.config.x.git_date
    end

    def kernel_version
      File.read("/proc/version").chomp
    end

    def ruby_version
      RUBY_VERSION
    end

    def rails_version
      Rails.version
    end

    def puma_version
      Puma::Const::PUMA_VERSION
    end

    def distro_version
      `. /etc/os-release; echo "$NAME $VERSION"`.chomp
    end

    def libvips_version
      version = `vips --version`
      version[/vips-([0-9.]+)/, 1]
    rescue StandardError
      nil
    end

    def ffmpeg_version
      version = `ffmpeg -version`
      version[/ffmpeg version ([0-9.]+)/, 1]
    rescue StandardError
      nil
    end

    def ffmpeg_installed?
      ffmpeg_version.present?
    end

    def mkvmerge_version
      `mkvmerge --version`.chomp
    rescue StandardError
      nil
    end

    def mkvmerge_installed?
      mkvmerge_version.present?
    end

    def exiftool_version
      `exiftool -ver`.chomp
    rescue StandardError
      nil
    end

    def exiftool_installed?
      exiftool_version.present?
    end

    def jemalloc_version
      Jemalloc.version
    end

    def jemalloc_installed?
      jemalloc_version.present?
    end

    def instance_error
      if !exiftool_installed?
        "ExifTool not installed"
      elsif !ffmpeg_installed?
        "FFmpeg not installed"
      elsif !mkvmerge_installed?
        "Mkvmerge not installed"
      else
        nil
      end
    end
  end

  concerning :RedisMethods do
    def redis_info
      return {} if Rails.cache.try(:redis).nil?
      Rails.cache.redis.with { |redis| redis.info("all") }
    rescue ::Redis::BaseError, ConnectionPool::TimeoutError => e
      DanbooruLogger.log(e, expected: true)
      {}
    end

    def redis_used_memory
      redis_info["used_memory_rss_human"]
    end

    def redis_version
      redis_info["redis_version"]
    end

    def redis_up?
      redis_version.present? && redis_info["loading"] == "0"
    end
  end

  concerning :PostgresMethods do
    def postgres_up?
      postgres_error.nil?
    end

    def postgres_error
      ApplicationRecord.connection.select_value("SELECT version()")
      nil
    rescue ActiveRecord::ActiveRecordError => error
      error.message
    end

    def postgres_version
      return nil unless postgres_up?

      ApplicationRecord.connection.select_value("SELECT version()")
    rescue ActiveRecord::ActiveRecordError
      nil
    end

    def postgres_active_connections
      return nil unless postgres_up?

      ApplicationRecord.connection.select_value("SELECT COUNT(*) FROM pg_stat_activity WHERE state = 'active'")
    rescue ActiveRecord::ActiveRecordError
      nil
    end

    # @return [Array<Hash>, nil] The migrations in this instance's code that haven't run on the database yet.
    def pending_migrations
      return nil unless postgres_up?

      ApplicationRecord.connection_pool.migration_context.open.pending_migrations.map do |migration|
        { version: migration.version, name: migration.name }
      end
    rescue ActiveRecord::ActiveRecordError
      nil
    end

    # @return [Array<Integer>, nil] The versions of the migrations that have run on the database but aren't in this
    #   instance's code, as when the database was migrated by newer code.
    def unknown_migrations
      return nil unless postgres_up?

      migration_context = ApplicationRecord.connection_pool.migration_context
      migration_context.get_all_versions - migration_context.migrations.map(&:version)
    rescue ActiveRecord::ActiveRecordError
      nil
    end

    def postgres_connection_stats
      return nil unless postgres_up?

      serialize_result(active_postgres_connections)
    rescue ActiveRecord::ActiveRecordError
      nil
    end

    def active_postgres_connections
      ApplicationRecord.connection.select_all("SELECT now() - xact_start AS transaction_duration, now() - query_start AS query_duration, application_name AS source, wait_event FROM pg_stat_activity WHERE state = 'active' ORDER BY 2 DESC, pid")
    end

    def serialize_result(result)
      result.rows.map do |row|
        row.each_with_index.to_h do |column_value, i|
          column_name = result.columns[i]

          if !column_value.nil? && result.column_types[column_name]&.type == :interval
            column_value = Danbooru::Helpers.duration_to_hhmmssms(ActiveSupport::Duration.parse(column_value).to_f.clamp(0.0..))
          end

          [column_name, column_value]
        end
      end
    end
  end

  memoize :redis_info, :kernel_version, :distro_version, :ffmpeg_version, :libvips_version
  memoize :postgres_error
end
