---
name: release
description: Release a commit to testbooru, betabooru, and production. Writes the changelog and test plan, reviews the commits for migrations, config changes, and other deploy risks before anything is pushed, moves origin/betabooru (and origin/testbooru if it is behind) to the commit after approval, waits for CI, then hands off to the deploy skill in the danbooru-infrastructure repo, which pushes production once the release is tested. Splits a large commit range into stages released one after another. Use when asked to release, ship a release, or release master or a given commit to production.
argument-hint: "[commit ref, default origin/master]"
---

# /release

Release one commit: write its changelog and test plan, review it, point `origin/betabooru` at it (and `origin/testbooru`, if it is behind), wait for CI, then hand off to the `deploy` skill in the danbooru-infrastructure repo. When the release is done, give the user the changelog to post.

Don't push `production` here. Every production pod pulls the `production` image when it starts, so once the branch is pushed, any pod restart deploys it, before the release is tested or its migrations have run. The deploy skill gives the user that push once testbooru-betabooru's tests pass.

Never push without the user's yes, and never deploy anything yourself. The deploy skill gives the user the commands to run.

In every report, mention only what needs the user to decide or do something, like a push to approve, a failed run, or a risk in the review. Leave out checks that passed and anything already explained.

## 1. Find the commit and the infrastructure repo

Resolve the ref the user gave, or `origin/master` by default, after fetching:

```bash
git fetch origin master testbooru betabooru production --tags
git rev-parse --verify '<ref>^{commit}'
```

Use the full sha from here on, not the ref, so a new push to master doesn't change what you release. Note the current `origin/production`, `origin/betabooru`, and `origin/testbooru` shas too, and the commit production runs, which is `<production>` below:

```bash
curl -s -A '<user agent from the infra repo's AGENTS.md>' https://danbooru.donmai.us/status.json | jq -r .version.danbooru_version
```

Use it, not `origin/production`, as the start of the changelog and the review, because the branch can be pushed ahead of what's deployed. If `origin/production` is ahead of it, tell the user that any production pod restart deploys the branch before the release is tested, and carry on. The deploy skill then has no production push to give.

CI autodeploys testbooru from its branch, which may already be ahead of the release. Only move it forward:

| testbooru | What to do |
|---|---|
| behind the commit (`git merge-base --is-ancestor origin/testbooru <sha>`) | push it with betabooru |
| already contains the commit (`git merge-base --is-ancestor <sha> origin/testbooru`) | leave it alone. It already runs the release's code, and moving it back would undo newer changes and leave its newer migrations unknown to the old code. |
| neither (it has commits that aren't in the release) | stop and ask. Someone may be testing a branch there. |

Stop and ask if:

- the commit isn't on `origin/master` (`git merge-base --is-ancestor <sha> origin/master`).
- betabooru or production isn't an ancestor of the commit. Moving it would be a force push, which drops commits from that site, like migrations already on betabooru or a hotfix on production.

If betabooru is already at the commit, there's nothing to push, but still write the changelog and review it, since the sites may not run it yet.

Find the danbooru-infrastructure checkout. Don't assume it's next to this repo. Look for a git repo whose `origin` is `danbooru/danbooru-infrastructure`, first among the session's working directories, then among this repo's sibling folders:

```bash
for d in ../*/; do git -C "$d" remote get-url origin 2>/dev/null | grep -q 'danbooru/danbooru-infrastructure' && echo "$d"; done
```

If none matches, ask the user for its path. Check that it has `.agents/skills/deploy/SKILL.md`.

If a `.agents/artifacts/release-*-plan.md` has stages that production doesn't run yet, and this session isn't already releasing it, continue that plan from its next stage instead of starting a new release, with any commits master has gained since as more stages (see [Release each stage](#release-each-stage)). Otherwise, if `<production>..<sha>` is large, [plan stages](#staged-releases) before going on.

## 2. Write the changelog and test plan

Run the [generate-changelog](../generate-changelog/SKILL.md) skill on `--commits=<production>..<sha>`. This is the public changelog for the forum, so keep it to what users will notice.

While you read the commits for it, write down how to check each changelog item on the live site, following the "Test the changes" section of `<infra repo>/.agents/skills/deploy/SKILL.md`. Keep this table out of the changelog:

| Changelog item | Commits | How to check it |
|---|---|---|
| Added X to the post sidebar | `abc123def` | `/posts/<id>` shows X in the sidebar |

Make each check exercise the fix the way users hit it, and check that the keys or input you plan to use don't trigger something else. For example, Caps Lock sends `G` without Shift, so holding Shift doesn't test a Caps Lock fix, and Shift+G may be a shortcut of its own. Mark items that can't be checked without logging in or changing something as untested.

## 3. Review the commits

Review the commits before anything is pushed, since a push to testbooru deploys it, and a problem is cheapest to fix now. The checklist lives in the deploy skill, so both skills check the same things: read the "2. Review the commits" section of `<infra repo>/.agents/skills/deploy/SKILL.md`, and do it here for `<production>..<sha>` (`git log --reverse --format='%h %s' <production>..<sha>`), with these differences:

- Read each commit with `git show` and the code around it in this checkout, not only the diff. Check new settings, secrets, and services against the infra repo's `k8s/`.
- Use the test plan from step 2 instead of planning the tests again.
- For each manual step, like a script in `script/fixes/`, read the script and write down how long it should take, what it locks or loads, and how to check afterwards that it worked, like a record on donmai.moe or an API query that should change.
- Leave out the column of sites that don't run each commit yet. The deploy skill fills it in from what the sites report.
- For `/security-audit`, offer to run it here, since it's a skill in this repo.

Save the changelog, the test plan, and the review to `.agents/artifacts/release-<YYYY-MM-DD>-<short sha>.md`, with the release sha at the top, and show them to the user. If something has to be fixed first, propose the fix and stop. Nothing has been pushed yet.

## 4. Push betabooru and wait for CI

Ask the user to approve the push, showing the exact command and each branch's old and new sha:

```bash
git push origin <sha>:refs/heads/betabooru     # add <sha>:refs/heads/testbooru if testbooru is behind
```

Push only after a yes. Without `--force`, git refuses if a branch moved since step 1; if so, fetch again and go back to step 1.

Each push starts a Pipeline run that builds that branch's image, and testbooru's run also deploys testbooru. Find the runs and watch them in the background:

```bash
gh run list -R danbooru/danbooru --workflow Pipeline --branch <betabooru or testbooru> --commit <sha>
gh run watch <run id> -R danbooru/danbooru --exit-status
```

The runs may take a few seconds to show up after the push. If GitHub skipped a build because the image for this commit already exists, the run still passes. If a run fails, find the failing step with `gh run view <run id> --log-failed`, report it, and stop.

The tests only run on `master`. Check the commit's run there, or the next `master` run that includes it, and report it. The deploy skill doesn't push `production` until it passes.

```bash
gh run list -R danbooru/danbooru --workflow Pipeline --branch master --limit 10
```

## 5. Hand off to the deploy skill

The deploy skill runs in the infrastructure repo, and usually in a different session: infra commands run in its devcontainer, and agent instances only reach one cluster and can't read this repo's `.agents/artifacts/`.

If this session can run the infra repo's commands in its devcontainer (see its AGENTS.md, and check that `bin/undeployed danbooru production` works there), run the deploy skill here, with its commands run from the infra repo. If the skill isn't in your skill list, read `<infra repo>/.agents/skills/deploy/SKILL.md` and follow it, resolving its relative links against that file.

Otherwise, give the user a prompt to paste into `/deploy` in an infra session, in one code block, short enough to paste:

```
/deploy Release <full sha>, from /release. betabooru is pushed and built<, and testbooru was moved to it | ; testbooru was already ahead>. production <isn't pushed yet | was already pushed>.

Review: <the review's risks and steps, one line per commit that has any, with how to check each manual step worked>

Test plan:
<the test plan table>
```

Tell the user to come back here when production is deployed and tested.

## 6. Post the changelog

When the user says production is done, update the changelog's date to the deploy date, and drop or reword items that the deploy skill found broken or didn't deploy. Give the user the final DText to post in the forum's Changelog thread (topic 17913). Don't post it yourself.

In a staged release, go on to the next stage instead, and post one changelog after the last stage (see below).

## Staged releases

A release with many commits is hard to review and test in one pass, and when something breaks after the deploy, it's hard to tell which commit did it. Split it into stages that are each released on their own, one after another, when `<production>..<sha>` has more than about 30 commits on master's first-parent history (`git rev-list --first-parent --count <production>..<sha>`) or about 60 in all, counting the commits inside merged PRs (`git rev-list --count <production>..<sha>`), or when it needs a stage boundary for one of the reasons below.

### Plan the stages

List the range's first-parent commits, which are master's own commits and PR merges, with what each one touches:

```bash
git log --first-parent --reverse --format='%h %s' <production>..<sha>
git log --first-parent --reverse --format='%h %s' --stat=200 <production>..<sha> -- db/migrate script/fixes config Gemfile.lock package-lock.json Dockerfile
```

End each stage at a first-parent commit, never inside a PR. Pick the boundaries so that:

- **The first stage ends at or after `origin/betabooru`,** since step 1 won't move betabooru back.
- **Each stage ends at a commit with its own Pipeline run on master** (`gh run list -R danbooru/danbooru --workflow Pipeline --branch master --commit <sha>`). CI only runs on the last commit of each push, and a stage without its own run is only gated by a later run that tests newer code. If a boundary needs a commit without one, say so in the plan.
- **Each step of a schema change that takes several deploys is in its own stage,** in the order [Migrations and deploys](../../../CONTRIBUTING.md#migrations-and-deploys) gives: a migration that adds a column comes before the code that uses it, and the code that stops using a column comes before the migration that drops it.
- **Risky changes are small stages of their own,** so they can be tested, watched, and rolled back alone: changes to the DText parser, uploads and media processing, logins, permissions, dependency or Dockerfile upgrades, and other changes that touch every page or every upload.
- **Settings and secrets are in place first.** If a commit needs a new setting or secret, put it in a stage after the user has applied it in the infra repo, or at the end.
- **Manual steps run with their stage.** Put a `script/fixes/` script in the stage that adds the code it needs, and a stage that needs the script's result after it.
- **The rest is grouped by area,** about 10 to 20 first-parent commits per stage. Low-risk commits like CI, tests, and docs go with their neighbors and don't need a stage of their own.

Show the plan to the user and get a yes before starting, and save it to `.agents/artifacts/release-<YYYY-MM-DD>-plan.md`:

| Stage | Ends at | Commits | Why it ends here | Migrations, config, and manual steps |
|---|---|---|---|---|
| 1 of 4 | `abc123def` forum: fix ... | 18 | before the upload changes in stage 2 | migration 20261212180000 |

### Release each stage

Release each stage with steps 1 to 5, using the stage's last commit as `<sha>` and its first as where the previous stage ended. Title its release file `Release <sha> (stage <n> of <m>)`, and say "stage <n> of <m>" in the `/deploy` prompt, so the deploy skill knows another stage follows.

Start a stage only after the previous one is deployed to production, its migrations and manual steps have run, and the user says it's done. Running step 1 again checks this, since production should then run the previous stage's last commit. If a stage found a problem, stop and ask whether to fix it on master first and plan the remaining stages again.

If master has moved on when a stage starts, and the user didn't give a ref, plan the new commits as more stages, so the release still ends at the current `origin/master`. Get a yes for the added stages as for the plan, and don't change the stages before them.

### Post the changelog

After the last stage, give the user one changelog for the whole release. Run `bin/generate-changelog --commits=<first stage's production>..<last stage's sha>` for its commit table and link, and fill in its sections from the stages' changelogs instead of reading the commits again. Date it the last stage's deploy date, and drop or reword the items that any stage found broken. Also drop fixes for bugs that an earlier stage of this release introduced, since they were never in a public release, which each stage's changelog can't tell.
