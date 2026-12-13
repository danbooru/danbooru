---
name: pr-review
description: Review a pull request or branch for bugs, security holes, performance problems, and code quality (simplicity, tests, comments, commit messages, CONTRIBUTING.md rules), with each finding checked by a second pass that tries to disprove it. Runs in CI on every PR through bin/review-pr. Use when asked to review a PR or branch the way CI does, or to work on the CI review prompts.
---

# PR review

The review has three passes, from the prompts in this folder:

1. [find-bugs.md](find-bugs.md) with [focus-correctness.md](focus-correctness.md) and [focus-security.md](focus-security.md): correctness, performance, and security bugs, each with a failure scenario.
2. [find-quality.md](find-quality.md): simplicity, comments, tests, project rules, and commit messages, capped to the most important few.
3. [verify.md](verify.md): a fresh pass that tries to disprove every candidate from 1–2, and keeps only what survives.

The bug finder traces each unit of the change to its callers, inputs, and guards, and lists what it traced as `coverage`, which keeps it from stopping at the diff.

The prompts are plain instructions with no tool names, so any agent CLI can run them. `bin/review-pr` runs them: it writes the diff, commit messages, and CONTRIBUTING.md to a context folder, runs passes 1–2 in parallel and pass 3 after them, each in a new read-only session confined to the repository, and returns the findings as JSON. The JSON schemas and the rule ids are in `bin/review-pr`. `bin/review-eval` measures the review against known bugs and clean commits.

## Running it

Review the current branch against `origin/master`:

```sh
bin/review-pr --base origin/master
```

The repository must be checked out at the head being reviewed. See `bin/review-pr --help` for the options.

## Changing the prompts

Measure every change with `bin/review-eval` on each model you use, and keep it only if it finds more of the known bugs without more noise on the clean commits. Keep the prompts free of tool names and model-specific features, and keep rules in CONTRIBUTING.md rather than copying them here.
