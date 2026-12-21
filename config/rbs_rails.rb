# frozen_string_literal: true

# Configures `bundle exec rbs_rails all`, which generates the RBS signatures in sig/rbs_rails for the models' columns,
# associations, and scopes, and for the route helpers. Rerun it after changing the database schema or routes.

# rbs_rails types Postgres array columns as their element type, e.g. `Pool#post_ids` as `Integer`. Wrap the element
# type in an Array in each of the column's attribute methods.
module RbsRailsArrayColumns
  SUFFIXES = [
    "", "=", "_changed?", "_change", "_was", "_previously_changed?", "_previous_change", "_previously_was",
    "_before_last_save", "_change_to_be_saved", "_in_database",
  ].freeze

  def generate
    klass.columns.select(&:array?).reduce(super) do |sig, column|
      element = sql_type_to_class(column.type)
      next sig if element == "untyped"

      names = SUFFIXES.map { column.name + it }
      sig.gsub(/^(\s*def (\S+?): )(.*)$/) do
        names.include?($2) ? $1 + $3.gsub(element, "::Array[#{element}]") : $&
      end
    end
  end
end
RbsRails::ActiveRecord::Generator.prepend(RbsRailsArrayColumns)

# rbs_rails declares associations on the model class, and leaves GeneratedAssociationMethods empty. Declare them in
# GeneratedAssociationMethods instead, so the self types of the models' method modules can include them.
module RbsRailsAssociationMethods
  def associations
    ""
  end

  def generated_association_methods
    super.sub(/^module \S+::GeneratedAssociationMethods\n/) { "#{$&}#{method(:associations).super_method.call}\n" }
  end
end
RbsRails::ActiveRecord::Generator.prepend(RbsRailsAssociationMethods)

# rbs_rails declares a method twice when an enum value and a scope have the same name (`Post.active`), or when a column
# is named like another column's dirty method (`pool_versions.name_changed`). A duplicate makes the whole class invalid,
# and Steep then skips the class's code without an error, so drop it.
module RbsRailsDuplicateMethods
  def generate
    seen = Set.new

    super.lines.reject do |line|
      seen.clear if line.match?(/^\s*(class|module) /)
      line =~ /^\s*def (\S+): / && !seen.add?($1)
    end.join
  end
end
RbsRails::ActiveRecord::Generator.prepend(RbsRailsDuplicateMethods)

RbsRails.configure do |config|
  config.ignore_model_if do |klass|
    # Models from gems.
    !Rails.root.join("app/models/#{klass.name.underscore}.rb").exist? ||
      # Its signature would declare GoodJob::BaseRecord with our ApplicationRecord as its superclass, which conflicts
      # with the superclass in GoodJob's own signatures.
      klass.name == "BackgroundJob"
  end
end
