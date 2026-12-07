---
name: document
description: Review and revise documentation until it's accurate, clear, and no longer than it needs to be. Has fresh subagents review it against the code in rounds, checks their findings, rewrites it with commands in command blocks and only the essential information, fixes links across the repo, and asks before committing. Use when asked to review, revise, tidy, trim, or rework a doc, to move material between docs, or to write up a procedure.
argument-hint: "[the doc or docs to work on, and anything to focus on]"
---

# /document

Works on `$ARGUMENTS`: one doc, a few related ones, or a procedure to write up. Read AGENTS.md and CONTRIBUTING.md first; their rules apply to everything here.

## 1. Read it and what it touches

- Read the whole doc, the docs it links to or overlaps with (`docs/`, CONTRIBUTING.md, and the `README.md` in each folder), and the code, scripts, and config it describes.
- Note who reads it and what they come for. A setup guide is used once, a folder README by someone about to change that code, a reference by search.

## 2. Have a fresh subagent review it

Start a new general-purpose subagent for each round, in the foreground, and don't edit while it runs. A reviewer that has seen your reasoning, or an earlier round, tends to agree with it. Brief it with:

- The repo path, AGENTS.md, CONTRIBUTING.md, the doc, and its readers.
- What the owner wants: clear and easy to understand, only the essential information, no longer than needed, commands in command blocks rather than prose.
- What to check: every command and claim against the files it depends on (name them), anything wrong, missing, out of order, or that won't run as written (context, namespace, variables, quoting, ports); duplication with other docs beyond a link; every sentence a reader wouldn't miss, quoted with a cut or shorter rewrite.
- What not to reopen: choices the owner already made, like the section structure or headings, and sections deliberately marked as untested outlines.
- The output: a prioritized list, each item quoting the passage with a concrete fix, under a word limit (about 800 words in the first round, 300 to 500 later). No praise.

## 3. Check the findings, then revise

Reviewers are sometimes wrong, so check each finding that changes a command or a claim against the code before acting on it. Then revise:

- **Cut** anything a reader wouldn't miss: rationale that belongs in a commit message, restated links, and anything another doc or a script's header already says.
- **Commands go in command blocks,** with a short comment on each line where it helps, not described in prose. Keep secrets out of shell history and other people's view (`read -rs`, `umask 077`).
- **Headings:** procedures are imperative ("Restart Postgres"); sections that group them are nouns ("Postgres").
- **One place per fact.** When moving material, leave a link behind only where readers will look for it, and update every link and code comment that pointed at the old place.
- **Don't guess.** Mark a procedure nobody has tested as "**This is an untested outline.**", and turn each step you're unsure of into a TODO.
- **Leave out concrete usernames, IPs, and hostnames** that aren't already in the surrounding docs; use placeholders like `<user>`.
- **Keep the owner's decisions.** When a finding contradicts something they asked for, don't apply it; list it in the report instead.

Then check every relative link and anchor in the repo still resolves:

```bash
ruby - <<'EOF'
def anchors(path) = File.readlines(path).grep(/\A#/).map { |l| l.sub(/\A#+/, "").strip.downcase.gsub(/[^\w\- ]/, "").tr(" ", "-") }.to_set
`git ls-files '*.md'`.split.each do |f|
  File.read(f).scan(/\]\(([^)#\s]*)(#[^)]+)?\)/) do |target, anchor|
    next if target.start_with?("http")
    path = target.empty? ? f : File.expand_path(target, File.dirname(f)).delete_prefix("#{Dir.pwd}/")
    if !File.exist?(path) then puts "missing #{f} #{target}"
    elsif anchor && path.end_with?(".md") && !anchors(path).include?(anchor[1..]) then puts "bad anchor #{f} #{target}#{anchor}"
    end
  end
end
EOF
```

## 4. Repeat until little remains

Run step 2 again with a new subagent, narrowing the brief to what still matters and saying it's fine to report that little remains. It usually takes three rounds. Stop when a round finds nothing wrong and only small cuts.

## 5. Report and commit

Tell the user what changed, grouped by kind: errors fixed, structure, cuts. Say plainly which parts are new procedure rather than moved or reworded text, since those need the owner's check. List what you left alone and why, and any open TODOs.

Ask before committing. When the change revises an unpushed commit for the same work, offer to fold it in and reword that commit's message if its scope grew; otherwise make a new commit, following CONTRIBUTING.md's commit message rules.
