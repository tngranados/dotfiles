---
name: pr-verdict
description: Use when the user asks for a verdict on a GitHub PR, e.g. "is this PR correct?", "should I approve this?", "any blockers on #123?", "can this be merged?". Reads the diff directly and ends with approve / request changes / comment. Not for reviewing local uncommitted work.
---

# PR Verdict

Give a verdict on one PR, read in this session. Do not start sub-agents,
`/code-review`, or any other review fan-out: they burn the session limit on a
question one careful read answers.

## Read

```bash
gh pr view <n> --json title,body,author,baseRefName,headRefName,files,reviews,comments,statusCheckRollup
gh pr diff <n>
```

- Read the linked task (`Link to task:` in the body) when the intent is unclear.
- Open the full file for any hunk whose correctness depends on surrounding
  code. Use `gh api repos/{owner}/{repo}/contents/<path>?ref=<headRefName>` or
  the local checkout if it is on that branch.
- Note failing checks. Before blaming the PR for one, check whether the same job
  fails on the base branch.

## Check

- The repository's `CLAUDE.md` / `AGENTS.md`, in particular its review
  checklist section (in alkimii: "Review Checklist (AI)" and "What NOT To Do").
  Go through it item by item against the diff.
- Correctness: does the code do what the PR and task say, including edge cases,
  nil/empty data, scoping, and migrations?
- Existing review comments: are they addressed?

Optional, when a claim depends on real data (counts, sizes, an affected-records
number in the PR body) and the user agrees: verify on staging with a read-only
Rails runner through `bin/ssh web -e staging`. Start the script with
`ActiveRecord::Base.connection.execute('SET default_transaction_read_only = on')`.
Staging runs the `staging` branch, so its code can differ from the PR.

## Report

1. **Verdict**: one of approve, request changes, or comment, with a one-line
   reason.
2. **Blockers**: each with `path:line`, what breaks, and the fix. Say "none" if
   there are none.
3. **Non-blocking**: short list, only items worth the author's time.
4. **Drafted comments**: ready-to-post text for each finding, with `path:line`,
   written for the author, who did not see this session.

Never approve, request changes, or post a comment until the user says so. After
their go-ahead, post exactly what they approved and give the link.
