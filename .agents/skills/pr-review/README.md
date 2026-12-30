# pr-review

Notes for changing the pr-review skill. The agent running a review reads only [SKILL.md](SKILL.md) and the prompts, so keep notes about maintaining the skill here, not there.

## Files

- [SKILL.md](SKILL.md): how to run a review: write the context folder, run the passes, and report the findings.
- [find-bugs.md](find-bugs.md), [find-quality.md](find-quality.md), [verify.md](verify.md): the prompts for each pass. Each holds its own rule ids and JSON output format.
- [.claude/agents/pr-review-pass.md](../../../.claude/agents/pr-review-pass.md): the Claude Code subagent the passes run in, without the project's instruction files.
- [.github/workflows/pr-review.md](../../../.github/workflows/pr-review.md): the same review in CI.

## Changing the prompts

Measure prompt changes with the eval in `.agents/artifacts/review-evals`, if you have it (it isn't committed), and keep a change only if it finds more of the known bugs without more noise on the clean changes. When a review misses a bug, add it to the eval as a case instead of adding a step to the prompts aimed at that bug.

## Keeping CI in step

CI runs the review on each new pull request with GitHub Agentic Workflows. It reads the prompt files from the base branch, but the steps in SKILL.md are copied into the workflow, so when you change them, change the workflow to match. Then run `gh aw compile pr-review`, and put back the `node-version` lines in the lock file if the compiler reset them, since Renovate manages them.

The workflow differs from SKILL.md only where CI has to:

- It checks for API credits first, with a one-token request, and skips the review if there are none left.
- It writes the context folder in a setup step, with the pull request's base commit in place of `master`.
- Its subagents are defined in the workflow itself, not in `.claude/agents/`, since the checkout is the pull request's and could edit them.
- Its subagents return their JSON, and the main agent writes `candidates.json`, since its Bash only allows a few read-only commands.
- It takes no arguments: it reviews the pull request at the `high` level, and every pass runs on the model and effort level set in the workflow.
- It posts the findings as a pull request review without asking first, with the ones on lines outside the diff in the review's body. It skips pre-existing findings and commit message findings, and has no closing message.
