# Rex

## How it is used with den

| den | Rex |
| --- | --- |
| desk | session, named after the desk |
| project (repository) | tab |
| work on the project | floating pane in its tab, minimized while not in use |

Each floating pane runs one agent, in a worktree of its own. The main checkout
stays free of work.

den knows nothing about this: which terminal a desk uses, and how, is up to the
person at it, so the rules live here.

### Why a session per desk, not per project

- Rex nests one level, tabs in a session. With that level spent on projects, the
  desk would shrink to a prefix in session names, and the session list would mix
  every desk's projects.
- A session keeps track of its active tab, the project used last. Nothing in Rex
  tracks which of a desk's sessions was used last, so with a session per project
  that would have to be recorded separately.

### Why the panes float

As a tab, a worktree sits beside its project as if it were another one, and
splits soon get too narrow. Rex has no groups or nested tabs, but a floating pane
belongs to its tab, and its programs keep running while it is minimized. Closing
the tab closes its floating panes too.

## Keys

| Key | Does |
| --- | --- |
| `ctrl+a w` | List the project's agents by pane name. Pick one to show it, or type a name to start another in a new worktree. |
| `ctrl+h/j/k/l` | Move to the nearest pane that way, floating ones included, seen from the centre of this one. With none there, focus stays; between splits it wraps around, as in tmux. |
| `ctrl+a f` | Minimize every floating pane of the tab, or bring them all back. Same as Rex's `⌥⇧⌘↩`. |
| `⌥⌘M` | Minimize the floating pane in use (Rex's own). |
| `⌥⌘↩` | Float the pane in use (Rex's own). |

- The list covers the session's panes that run an agent in the repository or one
  of its worktrees, with the branch and what the agent is doing. The name is the
  one in the pane's header: what Claude Code calls the session, or the label given
  with Rename Pane.
- The floating pane used last is on top and the one in use after the others, so
  `ctrl+a w` and Enter switches between two.
- A new name makes a worktree and starts Claude Code in it under that name. The
  branch is named after it by Haiku, which takes a few seconds, and starts from
  `origin/main`, so uncommitted files of the main checkout aren't there.
- Worktrees without an agent come last, by branch. Picking one starts an agent
  there.
- An agent whose directory was removed, as when it removes the worktree it was
  started in, is listed with a ⚠. Which worktree it works in now can't be told, so
  those without a known agent show `agent?` instead of `no agent`: look at that
  pane before starting another there. To clear it, quit the agent, `cd` to the
  worktree and start it again.
- A new pane opens at the size and place Rex's Float Pane gives a pane on the
  right half of the tab, a little further left and down when another is there
  already. The others stay as they are.
- Quitting the agent leaves a shell in the same directory. Closing the pane
  leaves the worktree and its branch as they are.

## Accounts

direnv picks the account of Claude Code and Codex (`CLAUDE_CONFIG_DIR`,
`CODEX_HOME`). Set it in an `.envrc` at the top of the desk: that covers every
repository below it and their worktrees, with one `direnv allow`.

direnv reads only the nearest `.envrc`, so one in a repository hides the desk's
unless it has `source_up_if_exists`. And a worktree doesn't get ignored files such
as `.envrc.local`, so an account set there is lost in it.

`ctrl+a w` loads direnv before it starts the agent. It starts nothing when that
fails, or when the worktree's account isn't the main checkout's.

## Worktrees

They are made and removed with workmux. `workmux add --headless` makes one without
the tab a plain `workmux add` opens. After the merge, `workmux rm --gone` removes
it; one that was never pushed needs `workmux rm <name>`.

## Editing

The config is linked from the main checkout, so `rex config reload` applies an
edit there without a rebuild. To try an action from a worktree first:

```sh
rex config check modules/terminal/rex/init.lua
rex do modules/terminal/rex/init.lua --action open_agent
```
