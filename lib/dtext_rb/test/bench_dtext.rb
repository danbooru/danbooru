require "benchmark/ips"
require "dtext"

cheatsheet = File.read("test/files/dtext.txt")
forum = File.read("test/files/forum-229443.txt")
wiki = File.read("test/files/touhou-wiki.txt")
comment = "Neko Tama-nee is the secret guardian of Danbooru. You must please her or you will not pass, you will perish."

Benchmark.ips do |bm|
  bm.report("ragel cheatsheet") { DTextParser.parse(cheatsheet) }
  bm.report("ruby cheatsheet") { DTextParser::Ruby.parse(cheatsheet) }

  bm.report("ragel forum #229443") { DTextParser.parse(forum) }
  bm.report("ruby forum #229443") { DTextParser::Ruby.parse(forum) }

  bm.report("ragel touhou wiki") { DTextParser.parse(wiki) }
  bm.report("ruby touhou wiki") { DTextParser::Ruby.parse(wiki) }

  bm.report("ragel comment") { DTextParser.parse(comment) }
  bm.report("ruby comment") { DTextParser::Ruby.parse(comment) }

  bm.compare!
end
