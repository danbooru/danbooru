# frozen_string_literal: true

class DropPgstattupleExtension < ActiveRecord::Migration[8.1]
  def up
    # Leave it installed if we don't own it or something depends on it, since it's harmless.
    execute <<~SQL.squish
      DO $$
      BEGIN
        DROP EXTENSION IF EXISTS pgstattuple;
      EXCEPTION WHEN insufficient_privilege OR dependent_objects_still_exist THEN
        RAISE WARNING 'Could not drop the unused pgstattuple extension: %', SQLERRM;
      END
      $$
    SQL
  end

  def down
    # Nothing uses the extension, and only a superuser can create it, so don't bring it back.
  end
end
