# frozen_string_literal: true

class AlignPoolsDescriptionToProd < ActiveRecord::Migration[8.1]
  include MigrationHelpers

  disable_ddl_transaction!

  def change
    change_column_default :pools, :description, from: nil, to: ""
    add_not_null_constraint :pools, :description
  end
end
