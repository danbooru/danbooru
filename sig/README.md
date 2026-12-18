# sig

Hand-written [RBS](https://github.com/ruby/rbs) type signatures for [Steep](https://github.com/soutaro/steep).

Most types are written inline, as `#:` and `# @rbs` comments next to the code, in the files the [Steepfile](../Steepfile) checks. This folder holds the types that can't be written inline, or that belong to code Steep doesn't check yet. Gem signatures come from the RBS collection (see [rbs_collection.yaml](../rbs_collection.yaml)), and the models' columns, associations, and scopes from [rbs_rails](https://github.com/pocke/rbs_rails), which generates them into `sig/rbs_rails` from the database (see [config/rbs_rails.rb](../config/rbs_rails.rb)). Neither is checked in.

```sh
bundle exec rbs collection install  # Install the gems' signatures, after changing gems.
bundle exec rbs_rails all           # Generate the models' signatures, after changing the database or routes.
bundle exec steep check             # Type check the files in the Steepfile.
```

Run `steep check` without file arguments. Steep only reads inline types from the files it checks, so checking a few files at a time gives errors about the classes in the others.

A method without `@rbs` types that overrides another method gets the overridden method's type. So an `initialize` method without types is an error, because `Object#initialize` and `ViewComponent::Base#initialize` take no arguments.

## Files

- [stubs.rbs](stubs.rbs): signatures for code outside the checked files, like `Danbooru.config`, for methods defined by metaprogramming in `Source::URL` and `Source::Extractor`, and for gems whose signatures are missing or incomplete.
- [core_extensions.rbs](core_extensions.rbs): the methods that `config/initializers/core_extensions.rb` adds to `String` and `Array`. RBS can't include `Danbooru::Extensions::String` into `String`, because the module's self type is `String`, so the `String` methods are copied here. Keep them in sync with the module.
- [danbooru/url.rbs](danbooru/url.rbs): the methods `Danbooru::URL` defines with `delegate`.
- [danbooru/delegates.rbs](danbooru/delegates.rbs): the methods the other classes in `app/logical/danbooru` define with `delegate`.
- [application_metrics.rbs](application_metrics.rbs), [current_user.rbs](current_user.rbs), [routes.rbs](routes.rbs), [tag_category.rbs](tag_category.rbs): methods defined by `delegate`, `attribute`, `module_function`, and `include` of a method call.
- [concerns.rbs](concerns.rbs), [application_record.rbs](application_record.rbs): self types for the concerns in `app/logical/concerns`, so Steep knows they run inside a model or its class. Inline RBS can't declare a module's self type.
- [helpers.rbs](helpers.rbs): self types for the view helpers, so they can call other view helpers.
- [source/extractors.rbs](source/extractors.rbs): each extractor's `parsed_url` and `parsed_referer`, typed as the URL classes it handles. Inline RBS can't narrow an attribute in a subclass, so without these an extractor could only call the methods of the base `Source::URL` class.

## What can't be written inline

- Methods defined by `delegate`, `class_attribute`, `define_method`, or other metaprogramming.
- A narrower type for an inherited attribute or method.
- Generic classes and interfaces.
- Methods defined in `class_methods do` blocks. Inline RBS reads them as instance methods, so calls to them are errors for now, and one with the same name as an instance method is a duplicate. Mark those with `# @rbs skip`, like methods that replace one rbs_rails generates (`Post#parent=`).

When you add a new extractor, or a `delegate` to a type-checked class, add its signatures here too. Steep's errors about missing methods point to the place. In extractors, call `parsed_url`'s methods directly instead of delegating to it, so Steep can type them through extractors.rbs.

Use the `types:` area for commits that add or fix types, wherever the code is.
