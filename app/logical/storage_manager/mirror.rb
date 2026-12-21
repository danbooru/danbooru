# frozen_string_literal: true

# A StorageManager that mirrors files across multiple storage backends.
class StorageManager::Mirror < StorageManager
  attr_reader :services

  # @rbs services: Array[StorageManager] -- The storage managers to mirror files to.
  # @rbs **options: untyped -- Options to pass to StorageManager.
  def initialize(services, **options)
    @services = services
    super(**options)
  end

  def store(src_file, dest_path)
    services.parallel_each do |service|
      service.store(src_file, dest_path)
    end
  end

  def delete(path)
    services.parallel_each do |service|
      service.delete(path)
    end
  end

  def open(path)
    services.first.open(path)
  end

  def file_url(path)
    services.first.file_url(path)
  end

  def base_url
    services.first.base_url
  end
end
