---
name: tidy-history
description: "Reorganize unpushed commits into a series of small, logical, well-ordered commits that follow CONTRIBUTING.md: squash fixups and follow-ups, group and reorder by area, rewrite the messages, and split the branch into stacked PRs when it's too long. Keeps a backup branch and checks the final tree is unchanged. Use before opening a PR, or when asked to clean up, squash, reorder, or tidy commits."
argument-hint: "[range, default <upstream>/<default branch>..HEAD] [how to group]"
---

# Tidy history

The rules for how commits and PRs should be structured are in [CONTRIBUTING.md](../../../CONTRIBUTING.md), not here. This skill is the steps for following them.

## 1. Find the range

- Default: `<base>..HEAD`, where `<base>` is the target repo's default branch, found as in the [pr-draft](../pr-draft/SKILL.md) skill's step 1. In a fork, `origin` may be the fork, so don't assume `origin/master`. Fetch first, so the range doesn't include commits that are already upstream. Use the range the user gives, if any.
- List the commits with `git log --reverse --format='%h %s' --stat <range>`.
- If any commit in the range has already been pushed somewhere others use, like the default branch or an open PR, stop and ask. Rewriting it needs a force push.

## 2. Read the rules

Read the CONTRIBUTING.md sections listed in the [pr-draft](../pr-draft/SKILL.md) skill's step 2, in full, every time.

## 3. Plan, and wait

Show a numbered table of the commits you'd end up with. For each one, list the old commits that go into it (oldest first), and say whether it's squashed, reordered, reworded, or kept as is. Say which reorders might conflict. List a commit that has to be split as one part per new commit, like `a1b2c3d (part: app/models/tag.rb)`.

Only change what breaks a rule in step 2. Leave commits and messages that already follow them as they are, even if you'd have written them differently.

If the branch should be split into stacked PRs, group the table by PR, and give each PR a one-line summary.

Write every resulting commit's message, including the ones kept as is, to `.agents/artifacts/commits-<branch>.md` (with `/` in the branch name replaced by `-`), so the user can edit them all at once. Write the messages by the rules in step 2. Put a numbered separator line before each message:

```
=== 1 (a1b2c3d d4e5f6a) ===
comments: fix deleted comments showing in search.

Body, if any.

=== 2 (9f8e7d6) ===
posts: fix 500 errors on invalid page params.
```

Link the file with the plan, then wait for the user to approve it. If nothing needs to change, say so and stop.

## 4. Back up

The working tree must be clean. If it has uncommitted changes, ask the user whether to commit them first, or do the rewrite in a separate worktree of the branch. Don't use `git stash`, which is shared with other worktrees.

Make a backup branch, `git branch <branch>-before-tidy`, and note the sha it points to as `<old tip>`.

## 5. Rewrite

Reread `.agents/artifacts/commits-<branch>.md` first, in case the user edited it, and write each message to its own temp file.

Don't use `git rebase -i`, which needs an interactive editor. Detach HEAD at the base, and cherry-pick the old commits back in the planned order. For each planned commit, cherry-pick its first old commit, the rest with `-n`, and amend with the message from the file:

```bash
git switch --detach <base>
git cherry-pick a1b2c3d
git cherry-pick -n d4e5f6a
git commit --amend -F <message file 1>
git cherry-pick 9f8e7d6
git commit --amend -F <message file 2>
```

To split a commit, cherry-pick it with `-n`, unstage it with `git reset -q`, then for each part, stage just that part and commit it with its message from the file. Stage whole files with `git add <files>`, or some hunks of a file by saving `git diff <file>` to a patch, deleting the other hunks from it, and running `git apply --cached <patch>`. After the last part, `git status --short --untracked-files=no` should show nothing.

If a cherry-pick conflicts, resolve it only if the right result is obvious, and say what you did. Otherwise run `git cherry-pick --abort` and `git switch <branch>`, which is still at `<old tip>`, and tell the user which commits conflict.

## 6. Check, then move the branch

- `git diff <old tip> HEAD` must be empty, unless the plan deliberately dropped something. If the plan also rebased the branch onto a newer base, compare the commits instead with `git range-diff <old base>..<old tip> <base>..HEAD`, where `<old base>` is `git merge-base <base> <old tip>`: only the planned squashes, splits, and rewordings should differ. If they don't, explain why, or give up with `git switch <branch>`.
- Run the tests for each commit that a reorder, squash, or split changed, if they'd catch a commit that no longer works without a later one.
- Move the branch only if it's still at `<old tip>`, then switch back to it:

  ```bash
  git update-ref refs/heads/<branch> HEAD <old tip>
  git switch <branch>
  ```

  If `update-ref` refuses, the branch moved in the meantime. Keep the new history with `git branch <branch>-tidied`, switch back to `<branch>`, and ask the user what to do.
- For a stack, create a branch at the last commit of each PR but the top one (`git branch <name> <sha>`).

Show the new `git log --format='%h %s' <base>..HEAD`, the backup branch name, and anything that didn't go as planned. Delete the backup branch once the user is happy with the result. Don't push.
