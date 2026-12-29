# Harena Todos

A local task manager written in V, with a UI-independent core, SQLite persistence
and a Linux desktop interface built with [vlang/ui](https://github.com/vlang/ui).
The current Linux build uses X11, or XWayland in a Wayland session.
The desktop follows the supplied dark three-panel reference: navigation,
grouped task list and live analytics or task details.

![Harena Todos Linux desktop interface](app.png)

## Build and run on Linux

Validated with V commit `45fd274825a34aa43cedcb1d77b19f5fceb94ab9` (0.5.3 development)
and UI commit `ff934e46656379ee41b37729865597fbbf00c8fe`. UI's custom renderer
requires a recent V build; the older 0.5.3 release alone is insufficient.

On Debian/Ubuntu, install a C compiler and the native development packages:

```sh
sudo apt-get install build-essential pkg-config libsqlite3-dev libx11-dev \
  libxi-dev libxcursor-dev libxrandr-dev libgl-dev libegl-dev fonts-dejavu-core
make ui-deps
make check
make run
```

`make ui-deps` installs the pinned UI dependency into the ignored
`.local/vmodules/ui` directory. It refuses to overwrite a different existing UI
checkout. `make build` creates `bin/harena-todos`; `make demo` runs the core-only
example. The core tests need SQLite but do not import the graphical library.

```sh
./bin/harena-todos --demo   # isolated in-memory sample workspace
./bin/harena-todos --smoke  # validate UI trees at four desktop widths
```

Normal startup creates an empty workspace under
`$XDG_DATA_HOME/harena-todos` or `~/.local/share/harena-todos`. The directory is
restricted to the user (0700), with database and JSON backup permissions of 0600.
Demo and smoke modes never read or write that workspace. On this development
machine, `. .local/dev-env.sh` enables the temporary build dependencies in `/tmp`.

## Desktop features

- All tasks, Inbox (uncategorized unfinished tasks), Today, Upcoming, Overdue,
  Anytime (no deadline), Completed and Archive views; category navigation.
- Instant title/notes search; grouping by category or priority; sorting by priority
  then deadline, deadline then priority, title, or manual order.
- Task creation and editing: title, Markdown source notes, category, P1–P4 priority,
  status, local deadline and manual position; completion checkbox, archive/restore,
  and confirmed permanent deletion of a task and its descendants.
- Category creation/editing/deletion with a color, icon name and optional active
  task quota. Non-empty categories cannot be deleted; move their tasks first.
- Live completion, completed/pending counts, streak, overdue count and average
  completion duration; seven-day productivity, category distribution and priority
  workload charts. Below 1200px analytics moves to its dedicated view; an editor
  opens as a right pane. Navigation and panel contents scroll independently.
- Automatic atomic JSON backup after changes and at startup. A backup failure
  displays a warning while preserving the successful SQLite mutation.

Shortcuts: **Ctrl+N** new task, **Ctrl+F** search, **Ctrl+S** save editor,
**Escape** close editor, **F5** refresh from SQLite. Task titles open their details.
Deadline input accepts `YYYY-MM-DD` or `YYYY-MM-DD HH:mm:ss` in system local time.
Date-only deadlines mean local midnight. Analytics and daily snapshots use UTC.

## Architecture

```text
src/
  main.v       Linux desktop entry point and isolated demo/smoke modes
  domain/      Separate entity files, inputs, filters, priorities, TaskStore contract
  storage/     SQLite repository, transactional migrations, categories, JSON exchange
  stats/       Pure calendar and streak rules
  app/         UI-independent controller, backup orchestration, XDG paths
  desktop/     vlang/ui layout, theme, task editor, events and charts
examples/      Core-only example
scripts/       Pinned UI installation and Linux GUI integration check
```

`domain.TaskStore` exposes task/category CRUD, tags, archive operations, aggregates,
snapshots and JSON exchange. The controller depends on this interface; SQLite
connections remain private. Concrete project methods and subtask relationships
from version 0.1 remain available. One Store owns one connection: do not copy an
open Store or share it across threads; open separate connections instead.

## Data contract and migrations

Schema **2** adds categories, manual order, archive timestamps and daily snapshots.
Existing schema-1 databases migrate transactionally, preserving IDs, projects,
parent relationships, timestamps and tag assignments. Task `description` becomes
`notes`; priorities convert from `urgent/high/normal/low` (3/2/1/0) to
`p1/p2/p3/p4` (1/2/3/4). Existing tasks remain uncategorized. Databases from newer
schema versions are rejected. Foreign keys are checked before committing a migration.

`TaskInput` completely replaces editable fields. Use `task.input()` to preserve
existing fields when changing one value. All timestamps are UTC Unix seconds;
zero deadline means no due date, zero relationship ID means none. Archive is a
separate explicit operation. Quotas count unarchived, unfinished tasks. Completion
and archive operate on the selected task only; deletion cascades to descendants.
Parents/children share a project, and cycles are rejected. Category assignments
are independent of the optional project hierarchy.

`TaskFilter` combines filters with AND. Omitted optional IDs mean any ID; explicit
zero selects no relationship. Normal queries omit archived tasks. Page size is
100 by default, maximum 1000; the desktop controller loads all pages. Search treats
SQL wildcard characters literally and uses SQLite's ASCII case folding. Tags are
trimmed, lowercased and attached idempotently. Dynamic SQL ordering uses fixed
allowlisted expressions; user values are bound parameters.

`export_json()` returns a versioned consistent snapshot. `import_json()` restores
into an **empty** database, preserves IDs/timestamps/archives and rolls back on
invalid references, cycles, quota overflow or invalid data. Import is available
through the repository API; a file import dialog is not part of this first UI.
Daily snapshots capture current totals on startup and mutations, upserting one
record per UTC day; they do not reconstruct days when the app was closed.

## Verification

```sh
make check                 # formatting and core/controller tests
make demo                  # core example
make ui-smoke              # compile and validate UI trees without opening a window
sudo apt-get install xvfb xauth xdotool
xvfb-run -a -s '-screen 0 1600x1000x24' python3 scripts/gui_smoke.py
```

Tests include v1 migration preservation, task/project CRUD, hierarchy cycles,
foreign keys, category quotas, quick views, sorting, archive/restore, JSON
roundtrips and rollback, aggregates, snapshots, writer contention, controller
persistence and backup failure behavior. The GUI check drives real Linux controls
against an isolated temporary workspace. CI also records the demo window as an
artifact using gg's recorder.

## Remaining scope

Windows and Android shells/lifecycle handling, drag-and-drop ordering, recurrence,
remote sync, rich Markdown preview, an import dialog and specialized category icon
rendering remain future work. The core already supports projects, subtasks and
tags; this first desktop editor focuses on the task/category workflow and preserves
those extra relationships when editing. Descriptions and databases are stored in
plain text; encryption and authentication are not implemented.

The source notes, UI reference, development report, databases, local dependencies,
credentials and build output are excluded from Git. No UI image is embedded in the
application: the screen consists of live controls and charts.
