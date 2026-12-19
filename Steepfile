# Type checks the files below with Steep, using the inline RBS type annotations (`#: () -> String?`) in their comments.
#
#   bundle exec rbs collection install  # Install the gems' type signatures, after changing gems.
#   bundle exec rbs_rails all           # Generate the models' type signatures, after changing the database or routes.
#   bundle exec steep check
#
# Types that can't be written inline are in sig/ (see sig/README.md).

target :app do
  check "app/logical", inline: true

  check "app/models", inline: true
  check "app/components", inline: true
  check "app/helpers", inline: true
  check "app/presenters", inline: true
  check "app/controllers", inline: true
  check "app/policies", inline: true
  check "app/jobs", inline: true
  check "app/mailers", inline: true
  check "test/application_system_test_case.rb", "test/test_helpers", inline: true
  check "config/initializers/core_extensions.rb", inline: true

  signature "sig"
end
