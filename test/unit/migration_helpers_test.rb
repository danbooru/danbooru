require "test_helper"

class MigrationHelpersTest < ActiveSupport::TestCase
  class AddNotNullMigration < ActiveRecord::Migration[8.1]
    include MigrationHelpers

    def change
      add_not_null_constraint :migration_helpers_tests, :name
    end
  end

  def migrate(direction)
    ActiveRecord::Migration.suppress_messages { AddNotNullMigration.migrate(direction) }
  end

  def nullable?
    @connection.columns(:migration_helpers_tests).find { |column| column.name == "name" }.null
  end

  context "MigrationHelpers" do
    setup do
      @connection = ApplicationRecord.connection
      @connection.execute("CREATE TABLE migration_helpers_tests (name text)")
    end

    context "#add_not_null_constraint" do
      should "make the column NOT NULL without leaving the check constraint behind" do
        migrate(:up)

        assert_equal(false, nullable?)
        assert_empty(@connection.check_constraints(:migration_helpers_tests))
      end

      should "fail if the column has NULL values" do
        @connection.execute("INSERT INTO migration_helpers_tests (name) VALUES (NULL)")

        assert_raises(ActiveRecord::StatementInvalid) { migrate(:up) }
      end

      should "make the column nullable again when reversed" do
        migrate(:up)
        migrate(:down)

        assert_equal(true, nullable?)
      end
    end
  end
end
