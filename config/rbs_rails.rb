# frozen_string_literal: true

# Configures `bundle exec rbs_rails all`, which generates the RBS signatures in sig/rbs_rails for the models' columns,
# associations, and scopes, and for the route helpers. Rerun it after changing the database schema or routes.
RbsRails.configure do |config|
  config.ignore_model_if do |klass|
    # Models from gems.
    !Rails.root.join("app/models/#{klass.name.underscore}.rb").exist? ||
      # Its signature would declare GoodJob::BaseRecord with our ApplicationRecord as its superclass, which conflicts
      # with the superclass in GoodJob's own signatures.
      klass.name == "BackgroundJob" ||
      # They have `name_changed` and `rating_changed` columns, whose `name_changed?` and `rating_changed?` methods
      # are generated twice, once for the column and once for dirty tracking of the `name` and `rating` columns.
      klass.name.in?(%w[PoolVersion PostVersion])
  end
end
