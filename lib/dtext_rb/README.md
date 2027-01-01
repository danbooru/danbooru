# DText

A Ruby library for parsing [DText](https://danbooru.donmai.us/wiki_pages/help:dtext),
[Danbooru](https://github.com/danbooru/danbooru)'s text formatting language.

# Installation

```bash
sudo apt-get install ruby ruby-dev g++ libc-dev make patch xz-utils ragel
gem install bundler
bundle install
bin/rake
```

# Usage

```bash
ruby -Ilib -rdtext -e 'puts DTextParser.parse("hello world")'
# => <p>hello world</p>
```

# Development

```bash
bin/rake clean
bin/rake compile
bin/rake test
bin/rake bench
```

To build in debug mode:

```bash
bin/rake clean
DTEXT_DEBUG=true bin/rake compile
```

To build with Clang:

```bash
MAKE="make --environment-overrides" CXX="/usr/bin/clang++" bin/rake
```

To count how much work the parser does, build it with `DTEXT_COUNT_WORK=true`. Then `DTextParser.work` returns the work
done by the last parse: one unit for each byte the parser reads, including bytes read again after backtracking, plus
the elements examined by loops in the action code. Unlike timing, the count is exact, so it shows superlinear growth
even on small inputs. The work per byte should stay the same as the input grows:

```bash
bin/rake clean
DTEXT_COUNT_WORK=true bin/rake compile
ruby -Ilib -rdtext -e '[1000, 2000, 4000, 8000].each { |n| s = "a" + " " * n + "b"; DTextParser.parse(s); p DTextParser.work.fdiv(s.size) }'
```

When you add a loop to the action code whose cost depends on the input, count it with the `DTEXT_WORK` macro in
`dtext.cpp.rl`. Rebuild without `DTEXT_COUNT_WORK` when you're done.

## Dumping the site's DText

To test parser changes against real DText, you can dump it from the database with `bin/dump-dtext.sql`. It's compressed on the database server, so it needs `zstd` there.

```bash
bash -o pipefail -c 'psql -X -v ON_ERROR_STOP=1 -U danbooru danbooru2 | nice zstd -T0 --long' < bin/dump-dtext.sql > dtext.jsonl.zst
```

If you don't have access to the database, you can scrape it from the API instead. The dump is a list of JSON objects, one per line:

```json
{"source":"comment.body","id":1234,"dtext":"See [[touhou]]."}
```

To see what a change does to the dump, build the old version of the parser in another folder, then compare it with the new one:

```bash
mkdir -p /tmp/dtext-old && git archive origin/master . | tar -x -C /tmp/dtext-old
(cd /tmp/dtext-old && bin/rake clean compile)
bin/rake compile
bin/compare-dtext dtext.jsonl.zst /tmp/dtext-old/lib lib
```

This prints how many rows changed, and writes the changed rows with their old and new HTML to `changed.jsonl` next to the dump.
