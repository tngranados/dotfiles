---
name: alkimii-ticket
description: Use when the user asks to create, draft, update, or link an Alkimii task/ticket (the Alkimii task boards reached through the Alkimii MCP tools), including adding a PR link to a ticket or a ticket link to a PR. Not for GitHub issues.
---

# Alkimii Ticket

Create or update a task on the Alkimii task boards with the Alkimii MCP tools:
`TasksList`, `TaskDetails`, `TaskBoards`, `TaskLists`, `CreateTask`,
`UpdateTask`, `LinkTasks`.

## Pick the board and list

The right board depends on the task and on who asks. Never assume a fixed one.

1. Look for related tickets first: `TasksList` with a `keyword`, or the
   tickets the conversation or the PR already mentions. Use their board and
   list.
2. Otherwise check where the user's recent tickets live: `TasksList` with
   `onlyAssigned: true`, then `TaskBoards` / `TaskLists` to read the names.
3. If it is still ambiguous, ask the user, offering the two or three likely
   boards by name.

## Create

- When the user asks for a draft, or the board, title, or scope is unclear,
  show the draft (board, list, title, description, priority, links) and wait
  for a go-ahead before `CreateTask`.
- Match sibling tickets: their title style, and a description of one or two
  lines. No headings, checklists, or investigation notes unless the siblings
  have them.
- Assign it to the user. Take their user ID from a ticket already assigned to
  them (`TasksList` with `onlyAssigned: true`, then `TaskDetails`).
- To relate it to an existing task, pass `linkTask` and `linkType`
  (`follow_up` when it continues that work, `related` otherwise). Use
  `LinkTasks` for links between existing tasks.

## Update

- Always call `TaskDetails` right before `UpdateTask`, even if you read the task
  earlier. The user may have edited it since.
- Build the new description from the description you just read. Keep the
  user's wording and only add or change what was asked.
- Send only the fields that change.

## Link PR and ticket both ways

When a PR exists for the task:

- Ticket → PR: add the full PR URL to the ticket description (re-read it
  first, as above).
- PR → ticket: fill the `Link to task:` line of the PR body. Copy the link
  format from a recent PR of the user's (`gh pr list --author @me --state all
  --json body --limit 5`). Read the body with `gh pr view <n> --json body`, edit
  only that line, and write it back with `gh pr edit <n> --body-file <file>`.
- Ask before editing a PR the user did not mention in this request.

Finish by giving the ticket link and saying what changed on the ticket and on
the PR.
