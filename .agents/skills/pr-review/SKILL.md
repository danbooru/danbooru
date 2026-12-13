---
name: pr-review
description: Review a pull request or branch for bugs, security holes, performance problems, and code quality (simplicity, tests, comments, commit messages, CONTRIBUTING.md rules), with each finding checked by a second pass that tries to disprove it. Use when asked to review a PR, branch, or commit range.
argument-hint: "[low | medium | high] [PR | branch | base..head] [--no-verify] [--comment] [--model M] [--effort E] [--verify-model M] [--verify-effort E]"
---

# PR review

The review has three passes, each run from a prompt in this folder:

1. **Bugs:** [find-bugs.md](find-bugs.md). Finds correctness, performance, and security bugs, each with a failure scenario.
2. **Quality:** [find-quality.md](find-quality.md). Finds problems with simplicity, duplication, better approaches, comments, tests, project rules, and commit messages.
3. **Verify:** [verify.md](verify.md). Tries to disprove every candidate from passes 1 and 2.

## Arguments

`/pr-review [level] [target] [--no-verify] [--comment] [--model M] [--effort E] [--verify-model M] [--verify-effort E]`

- `level`: how the passes are split up, from cheapest to most thorough. By default, `high`.
  - `low`: you run passes 1 and 2 yourself, in your own context, and skip pass 3.
  - `medium`: one subagent runs passes 1 and 2, and another runs pass 3.
  - `high`: each pass runs in a subagent of its own, with passes 1 and 2 in parallel.
- `target`: what to review. By default, the current branch's commits that aren't on `origin/master`.
  - A PR number or URL.
  - A branch name, reviewed from where it branched off `origin/master`.
  - A commit range `base..head`, reviewed from `base` to `head`. `base..` means up to `HEAD`.
- `--model` and `--effort`: the model and effort level for passes 1 and 2. By default, your own.
- `--verify-model` and `--verify-effort`: the same for pass 3. By default, the same effort as passes 1 and 2, and a smaller, faster model if you can choose one, like Sonnet when they run on Opus, since checking a finding is easier than finding it.
- `--no-verify`: skip pass 3, and report every candidate unchecked.
- `--comment`: after the report, draft the findings as comments on the PR, and post them as a review once the user approves (see step 5). Only for a PR.

Pass the models and effort levels to your subagent tool as given; in Claude Code, these are the Agent tool's `model` and `effort`. If your tool can't set one, say so in one line and use its default. At `low`, the passes run on your own model, so `--model` and `--effort` don't apply.

## 1. Check out the change

The prompts expect the working directory to be the repository at the change's head. Run `git fetch origin master`, and check out the PR (`gh pr checkout <number>`) or branch, in a new worktree if the current checkout has other work. For a commit range, check out `head`, detached, in a new worktree, unless it's already checked out. If you made a worktree, don't enter it until the context folder is written: worktree sessions refuse the command below.

## 2. Write the context folder

Write the context folder outside the repository with one command, with `repo` set to the checkout's absolute path. For a commit range, set `base` to the range's `base` instead:

```bash
repo=<checkout>
base=$(git -C "$repo" merge-base origin/master HEAD)
dir=$(mktemp -d /tmp/pr-review-XXXX)
git -C "$repo" diff "$base" HEAD > "$dir/change.diff"
git -C "$repo" log --reverse --format='commit %h%n%n%B' "$base..HEAD" > "$dir/commits.txt"
git -C "$repo" show master:CONTRIBUTING.md > "$dir/rules.md"
for name in find-bugs find-quality verify; do git -C "$repo" show "master:.agents/skills/pr-review/$name.md" > "$dir/$name.prompt.md"; done
echo "$dir"; git -C "$repo" diff --stat "$base" HEAD | tail -1; cat "$dir/commits.txt"
```

It takes the rules and prompts from your local `master`, not the change, so a change can't edit the rules or prompts it's reviewed with. Then enter the worktree, if you made one.

## 3. Run the passes

Tell each subagent to follow the instructions in its prompt file, with `{{context_dir}}` set to the context folder's absolute path, to write the prompt's JSON, and nothing else, to the output file below in the context folder, and to reply only "done". Give it nothing else, not your own view of the change, so the reviews stay independent.

Start the subagents with as little context as your tool allows: without the project's instruction files (AGENTS.md, CLAUDE.md) and with only the tools to read files, run commands, and write the output file. The prompts read the rules from `rules.md`, so they don't need anything else, and each pass is much cheaper. In Claude Code, use the `pr-review-pass` subagent type (`.claude/agents/pr-review-pass.md`); elsewhere, use whatever subagent your tool has.

Run passes 1 and 2 with the `--model` and `--effort` arguments, and pass 3 with `--verify-model` and `--verify-effort`.

1. Run passes 1 and 2. Their output files are `bugs.json` and `quality.json`.
   - `low`: follow the instructions in each prompt file yourself, one after the other, and write each output file.
   - `medium`: run both in one fresh subagent, telling it to follow each prompt file in turn and write both output files.
   - `high`: run them in parallel, each in a fresh subagent.
2. Number the findings and write them to `candidates.json`, without retyping them:

   ```bash
   cd <context folder> && ruby -rjson -e 'all = %w[bugs.json quality.json].flat_map { |f| JSON.parse(File.read(f))["findings"] }; File.write("candidates.json", JSON.pretty_generate(all.each.with_index(1).map { |c, i| { "id" => i }.merge(c) })); puts all.size'
   ```

3. If there are any candidates, and the level isn't `low` and `--no-verify` isn't set, run pass 3 in another fresh subagent, with `verdicts.json` as its output file. Then read `candidates.json` and `verdicts.json`.
4. Apply each verdict to its candidate, taking the verifier's `origin`, `severity`, `line`, and `snippet`. Drop the `DISPROVED` candidates. Without pass 3, keep every candidate, with severity `warning` for bugs, `note` for quality findings, and no verdict. For findings with a file, check the line with `grep -n` for the snippet, and use the line where the snippet is if they differ.

## 4. Report

Order the findings with origin `new` most severe first (`error`, then `warning`, then `note`), then the `pre-existing` ones.

If you have a tool for reporting review findings, like Claude Code's `ReportFindings`, call it once with all of them, or with an empty list if nothing survived, and don't also list them as text. For `ReportFindings`, fill in each finding as follows; map the same fields for other tools:

| Field | Value |
|---|---|
| `file`, `line` | the finding's |
| `summary` | the title, then the fix |
| `short_summary` | the title, cut to 60 characters |
| `failure_scenario` | the scenario |
| `category` | the rule id |
| `severity` | `important` for new `error` and `warning`, `nit` for new `note`, `pre_existing` for pre-existing |
| `verdict` | `CONFIRMED` or `PLAUSIBLE`, or left out without pass 3 |

The tool needs a file, so commit message findings go in your closing message, as do findings past the tool's limit of 32.

Without such a tool, list every finding in your closing message in the format below, most severe first, with the pre-existing ones after the rest. If there are more than about 10 findings, write them to a markdown file in `.agents/artifacts/`, starting with a summary table, and give the user its path and the most severe findings.

Keep the closing message to what needs the user's attention: the findings that aren't in the tool call. Give each as a bullet, with the title in bold, then where it is (`file:line`, or the commit's hash), the scenario, and the fix on its own line:

```markdown
- **The commit title doesn't follow the `<area>: <description>.` form.** Commit a1b2c3d4 is titled "Fixed the bug".
  **Fix:** retitle it `comments: fix deleted comments showing in the API.`
```

Start with the first bullet, with no introduction. If every finding is in the tool call, say nothing more; if nothing survived at all, say so in one line. Don't repeat, count, or point to the reported findings, and leave out the verifier's evidence, how many candidates it disproved, the checkout or worktree, and what you didn't do, like running tests or posting to GitHub.

Don't post the review to GitHub unless the user asks you to or passed `--comment`, and then only as step 5 says. Report security findings privately (see SECURITY.md), not in public comments.

Delete the context folder when you're done, and leave the worktree if you entered one.

## 5. Post the findings as PR comments

Only with `--comment`, or when the user asks you to post the review.

1. Write the drafts to `.agents/artifacts/pr-review-<number>.md` in the main checkout, not in a worktree, so the user can edit it. Give each finding with a line in the diff a section headed `## <file>:<line>`, with the title in bold, the scenario, and the fix on its own line, written to the PR's author. Put the rest under `# Review` at the top, with their `file:line` or commit hash: commit message findings, and lines GitHub can't comment on because they aren't in the diff:

   ```markdown
   # Review

   - **The commit title doesn't follow the `<area>: <description>.` form.** Commit a1b2c3d4 is titled "Fixed the bug".

   ## app/javascript/src/javascripts/autocomplete.js:231

   **Tab is swallowed in fields with no matches.** Type a tag that doesn't exist and press Tab. Focus stays in the field.

   **Fix:** let Tab through when the only menu item is "No results".
   ```

   Leave out security findings, which go in a private report instead, and pre-existing findings, unless the user asks for them. Say in one line which ones you left out.
2. Give the user the file's path and its contents, and ask them to edit it if they want, then confirm. Don't post until they say yes.
3. Read the file again, since the user may have changed it, and post it as one review:

   ```bash
   ruby -rjson -e 'body, *rest = File.read(ARGV[0]).sub(/\A# Review\n/, "").split(/^## (\S+):(\d+)\n/); puts JSON.generate({ "event" => "COMMENT", "body" => body.strip, "comments" => rest.each_slice(3).map { |path, line, text| { "path" => path, "line" => line.to_i, "side" => "RIGHT", "body" => text.strip } } })' <draft> | gh api repos/danbooru/danbooru/pulls/<number>/reviews --input - --jq .html_url
   ```

   If GitHub rejects a line, move that comment under `# Review` with its `file:line`, and post again. Give the user the review's URL.
