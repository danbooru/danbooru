# frozen_string_literal: true

# Marks images as private on the image server. Each private image has a small marker file on the server, like
# `/private/d3/4e/d34e4cf0a437a5d65f8e82b7bcd02606.private`.
#
# This only protects images if the image server and Cloudflare are set up to check the markers and the signatures in image
# URLs. See `private_image_key` in config/danbooru_default_config.rb.
#
# Run `bin/booructl media update-markers` to update the markers.
class PrivateImageMarker
  class Error < StandardError; end

  BATCH_SIZE = 100

  # The max number of URLs Cloudflare accepts per purge request.
  MAX_PURGE_URLS = 100

  # Add or remove the markers of the images, depending on whether they're private now, then purge them from Cloudflare,
  # because the label is cached with the image.
  #
  # @rbs md5s: Array[String] -- The md5s of the images. At most BATCH_SIZE.
  def self.update!(md5s) #: void
    storage = Danbooru.config.storage_manager
    private_md5s = MediaAsset.active.private_only.where(md5: md5s).pluck(:md5)

    Danbooru::Tempfile.create do |file|
      file.write("private")
      file.flush
      private_md5s.parallel_each { |md5| storage.store(file, marker_path(md5)) }
    end

    (md5s - private_md5s).parallel_each { |md5| storage.delete(marker_path(md5)) }
    purge!(md5s)
  end

  # Only purge the URLs without tags in the filename. The Cloudflare Snippet removes the tags and the query string from
  # the URL before fetching an image, so the copies cached under other URLs aren't used.
  def self.purge!(md5s)
    urls = MediaAsset.where(md5: md5s).flat_map(&:variants).map(&:file_url).uniq

    urls.each_slice(MAX_PURGE_URLS) do |slice|
      response = CloudflareService.new.purge_cache(slice)
      raise Error, "Cloudflare purge failed (status: #{response.status})" if response.present? && !response.status.success?
    end
  end

  # The image server has to look for the same path, so change both together.
  def self.marker_path(md5) #: String
    "/private/#{md5[0..1]}/#{md5[2..3]}/#{md5}.private"
  end

  private_class_method :purge!, :marker_path
end
