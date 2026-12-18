---
name: pr-draft
description: "Get a branch ready for a pull request and draft its title and description: check the commits and messages against CONTRIBUTING.md, tidy them and split them into stacked PRs if needed, have a fresh agent check everything, show the drafts for approval, and only then push and open the PRs. Also rewrites existing PR descriptions. Use whenever a PR is about to be opened or its title or description changed, by any means (`gh pr create`, `gh pr edit`, another skill or command), and when asked to draft, write, open, or create a PR."
argument-hint: "[branch or PR number] [notes on what to emphasize]"
---

# PR draft

Nothing leaves the machine until the user approves the drafts. That means no `git push`, `gh pr create`, or `gh pr edit` before a clear yes.

The rules for what makes a good PR are in [CONTRIBUTING.md](../../../CONTRIBUTING.md), not here. This skill is the steps for following them.

## New PR

### 1. Find the target and collect the facts

- **Target repo:** the one `gh repo set-default --view` prints. If none is set, or it is a fork the user owns (`gh repo view <repo> --json isFork,parent`), ask the user which repo the PR is for, suggesting the parent. Call it `<repo>` below, and the remote in this checkout that points at it `<upstream>`. If no remote points at it, ask before adding one.
- **Base:** `<upstream>/<default branch>` (`gh repo view <repo> --json defaultBranchRef`), after fetching it, or the parent branch of a stacked PR.
- **Branch:** the current branch. Stop and ask if HEAD is detached or on the default branch.
- **Commits:** `git log --reverse --format='%h %s%n%b' --stat <base>..HEAD`.
- **Linked issues**, if any: `gh issue view <n> --repo <repo>`.

### 2. Read the rules

Read these sections of [CONTRIBUTING.md](../../../CONTRIBUTING.md) in full, every time, including the parts that seem obvious:

- [Issues and pull requests](../../../CONTRIBUTING.md#issues-and-pull-requests): what has to be true before opening a PR, its title and description, its commits, and when to stack PRs.
- [Commit messages](../../../CONTRIBUTING.md#commit-messages): for the commits.
- For security fixes, [SECURITY.md](../../../SECURITY.md).

### 3. Check the branch

Check it against the "Submitting pull requests", "Commits in a pull request", and "Stacked pull requests" lists:

- The branch merges cleanly into the base (`git merge-tree --write-tree <base> HEAD` exits 0). If it doesn't, it needs rebasing, as part of the tidy-history plan below.
- Tests and linters pass for the changed files.
- Every commit message follows the rules.
- The commits are small, logical, and in a sensible order, with fixups and follow-ups squashed in.
- The branch is split into stacked PRs where it should be.

If the commits or their messages need work, or the branch should be split, use the [tidy-history](../tidy-history/SKILL.md) skill, which shows its plan and waits for the user before rewriting anything. Only change what breaks a rule: leave commits and messages that already follow them as they are. Tell the user about anything else that isn't met, like failing tests, and ask whether to fix it first.

### 4. Write the drafts

Write one draft per PR to `.agents/artifacts/pr-<branch>.md` (with `/` in the branch name replaced by `-`) in the current checkout or worktree, with the title on the first line, a blank line, then the description. Link each file by its absolute path.

In a stack, PR numbers aren't known yet, so write `Builds on #<parent branch>.` (or, from a fork, the wording CONTRIBUTING.md gives for forks), and fill in the number in step 7, after opening the parent. Tell the step 5 checker it's a placeholder.

### 5. Have a fresh agent check it

Start a subagent with no access to this conversation (or, if you can't, ask the user to run this check in a fresh session), and give it only the draft files, the commit range of each PR, and the CONTRIBUTING.md sections from step 2 to read in full. Ask it to:

1. List every rule in those sections that applies to the PRs' titles, descriptions, commits, or commit messages, including the ones that only apply sometimes.
2. For each rule, say whether the PRs pass, fail, or the rule doesn't apply, quoting what fails.
3. Say what could be cut without losing anything a reviewer needs, and anything a reviewer couldn't follow without the conversation.

Fix the failures, using `tidy-history` again for the commits if needed, and revise the drafts from its answers. If that changes the commits, show the new plan together with the drafts in step 6, instead of stopping twice.

### 6. Show the drafts, then wait

Show the link to each draft and its full text. For each PR, add one line with the repo it targets, its base, where its branch will be pushed (remote and branch name), and whether it'll be opened as a draft or ready for review (as the user asked; ready if they didn't say). Don't list the commits or changed files. Then wait.

If the user edits a draft, reread it before posting, and post their version.

### 7. Push and open it

After a clear yes, write each description (everything after the title line) to a temp file, then push and open the PRs, from the bottom of the stack up, filling in each `Builds on` number as you go.

If the user can push to `<repo>` (`gh repo view <repo> --json viewerPermission` says `WRITE`, `MAINTAIN`, or `ADMIN`):

```bash
git push -u <upstream> <branch>
gh pr create --repo <repo> --base <base branch> --head <branch> --title "<title>" --body-file <description file> [--draft]
```

Otherwise, push to the remote that points at the user's fork of `<repo>`, and take `<fork owner>` from its URL. If there's no such remote, ask the user; don't create a fork without asking. Then open the PR from it:

```bash
git push -u <fork remote> <branch>
gh pr create --repo <repo> --base <base branch> --head <fork owner>:<branch> --title "<title>" --body-file <description file> [--draft]
```

Give each link as `[<repo>#N](https://github.com/<repo>/pull/N)`.

## Updating an existing PR

1. Read it: `gh pr view <n> --repo <repo> --json title,body,baseRefName,headRefName,commits`.
2. Follow steps 1 to 6 above, writing to `.agents/artifacts/pr-<n>.md`, and show the new version next to the old one. If the commits need work, say that it needs a force push.
3. After a yes, push the rewritten commits if there are any (`git push --force-with-lease <remote> <branch>`), then `gh pr edit <n> --repo <repo> --title "<title>" --body-file <description file>`.
