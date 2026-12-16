# frozen_string_literal: true

class RenameNameAndEmailOnDmcaRequests < ActiveRecord::Migration[8.1]
  def change
    rename_column :dmca_requests, :name, :submitter_name
    rename_column :dmca_requests, :email, :submitter_email
  end
end
