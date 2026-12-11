# frozen_string_literal: true

class ChangeIndexIpBansOnIpAddrToGist < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def up
    remove_index :ip_bans, :ip_addr, name: "index_ip_bans_on_ip_addr", algorithm: :concurrently, if_exists: true
    add_index :ip_bans, :ip_addr, name: "index_ip_bans_on_ip_addr", using: :gist, opclass: :inet_ops, algorithm: :concurrently, if_not_exists: true
  end

  def down
    remove_index :ip_bans, :ip_addr, name: "index_ip_bans_on_ip_addr", algorithm: :concurrently, if_exists: true
    add_index :ip_bans, :ip_addr, name: "index_ip_bans_on_ip_addr", algorithm: :concurrently, if_not_exists: true
  end
end
