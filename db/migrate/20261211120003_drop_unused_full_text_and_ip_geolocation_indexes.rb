# frozen_string_literal: true

class DropUnusedFullTextAndIpGeolocationIndexes < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def up
    remove_index :dmails, name: :index_dmails_on_title_and_body_tsvector, algorithm: :concurrently, if_exists: true
    remove_index :wiki_pages, name: :index_wiki_pages_on_title_and_body_tsvector, algorithm: :concurrently, if_exists: true
    remove_index :tags, name: :index_tags_on_name_prefix, algorithm: :concurrently, if_exists: true
    remove_index :ip_geolocations, :carrier, algorithm: :concurrently, if_exists: true
    remove_index :ip_geolocations, :created_at, algorithm: :concurrently, if_exists: true
    remove_index :ip_geolocations, :latitude, algorithm: :concurrently, if_exists: true
    remove_index :ip_geolocations, :longitude, algorithm: :concurrently, if_exists: true
    remove_index :ip_geolocations, :region, algorithm: :concurrently, if_exists: true
    remove_index :ip_geolocations, :time_zone, algorithm: :concurrently, if_exists: true
    remove_index :ip_geolocations, :updated_at, algorithm: :concurrently, if_exists: true
  end

  def down
    add_index :dmails, "(to_tsvector('english', title) || to_tsvector('english', body))", name: :index_dmails_on_title_and_body_tsvector, using: :gin, algorithm: :concurrently, if_not_exists: true
    add_index :wiki_pages, "(to_tsvector('english', title) || to_tsvector('english', body))", name: :index_wiki_pages_on_title_and_body_tsvector, using: :gin, algorithm: :concurrently, if_not_exists: true
    add_index :tags, "regexp_replace(name, '([a-z0-9])[a-z0-9'']*($|[^a-z0-9'']+)', '\\1', 'g') gin_trgm_ops", name: :index_tags_on_name_prefix, using: :gin, algorithm: :concurrently, if_not_exists: true
    add_index :ip_geolocations, :carrier, algorithm: :concurrently, if_not_exists: true
    add_index :ip_geolocations, :created_at, algorithm: :concurrently, if_not_exists: true
    add_index :ip_geolocations, :latitude, algorithm: :concurrently, if_not_exists: true
    add_index :ip_geolocations, :longitude, algorithm: :concurrently, if_not_exists: true
    add_index :ip_geolocations, :region, algorithm: :concurrently, if_not_exists: true
    add_index :ip_geolocations, :time_zone, algorithm: :concurrently, if_not_exists: true
    add_index :ip_geolocations, :updated_at, algorithm: :concurrently, if_not_exists: true
  end
end
