"""Linux integration check. Run under xvfb-run after `make build`."""

import json
import os
from pathlib import Path
import sqlite3
import subprocess
import tempfile
import time


def xdo(*args):
    return subprocess.check_output(["xdotool", *map(str, args)], text=True).strip()


def wait_for(predicate, description):
    deadline = time.monotonic() + 12
    while time.monotonic() < deadline:
        if predicate():
            return
        time.sleep(0.1)
    raise AssertionError(description)


with tempfile.TemporaryDirectory(prefix="harena-gui-") as directory:
    env = {**os.environ, "XDG_DATA_HOME": directory}
    # A recorder run belongs to the separate screenshot check.
    for key in ("VGG_SCREENSHOT_FRAMES", "VGG_STOP_AT_FRAME"):
        env.pop(key, None)
    with tempfile.TemporaryFile(mode="w+") as log:
        process = subprocess.Popen(["./bin/harena-todos"], env=env, stdout=log, stderr=log)
        try:
            window = subprocess.check_output(
                ["xdotool", "search", "--sync", "--name", "^Harena Todos$"],
                text=True, timeout=20,
            ).splitlines()[0]
            xdo("windowfocus", "--sync", window)
            database = Path(directory) / "harena-todos" / "todos.db"

            def scalar(sql):
                with sqlite3.connect(database) as connection:
                    return connection.execute(sql).fetchone()[0]

            def click(x, y):
                xdo("mousemove", "--window", window, x, y, "click", 1)
                time.sleep(0.2)

            def key(value):
                xdo("key", "--clearmodifiers", value)
                time.sleep(0.2)

            def type_text(value):
                xdo("type", "--clearmodifiers", "--delay", 15, value)

            key("ctrl+n")
            click(1140, 134)
            type_text("Task from Linux UI")
            click(1140, 240)
            type_text("Markdown notes from the UI")
            key("ctrl+s")
            wait_for(lambda: scalar("SELECT count(*) FROM tasks") == 1, "Task creation failed")
            assert scalar("SELECT title FROM tasks") == "Task from Linux UI"
            assert scalar("SELECT notes FROM tasks") == "Markdown notes from the UI"

            click(280, 270)
            wait_for(lambda: scalar("SELECT status FROM tasks") == 2, "Completion toggle failed")
            click(500, 267)
            click(1140, 134)
            key("ctrl+a")
            type_text("Edited from Linux UI")
            key("ctrl+s")
            wait_for(lambda: scalar("SELECT title FROM tasks") == "Edited from Linux UI", "Task editing failed")

            click(110, 725)
            click(1140, 196)
            type_text("UI category")
            key("ctrl+s")
            wait_for(lambda: scalar("SELECT count(*) FROM categories") == 1, "Category creation failed")

            click(500, 267)
            click(1100, 765)
            wait_for(lambda: scalar("SELECT archived_at FROM tasks") > 0, "Task archive failed")
            click(110, 449)
            click(500, 267)
            click(1100, 765)
            wait_for(lambda: scalar("SELECT archived_at FROM tasks") == 0, "Task restoration failed")

            backup = Path(directory) / "harena-todos" / "backup.json"

            def backup_is_current():
                if not backup.exists():
                    return False
                snapshot = json.loads(backup.read_text())
                return (
                    len(snapshot["tasks"]) == 1
                    and snapshot["tasks"][0]["title"] == "Edited from Linux UI"
                    and snapshot["tasks"][0]["archived_at"] == 0
                    and len(snapshot["categories"]) == 1
                )

            wait_for(backup_is_current, "Automatic backup is not current")
            contents = json.loads(backup.read_text())
            assert contents["tasks"][0]["title"] == "Edited from Linux UI"
            assert contents["tasks"][0]["archived_at"] == 0
            assert len(contents["categories"]) == 1
            print("Linux UI check passed: create, notes, completion, edit, category, archive, restore, backup.")
        except BaseException:
            log.seek(0)
            print(log.read())
            raise
        finally:
            process.terminate()
            try:
                process.wait(timeout=5)
            except subprocess.TimeoutExpired:
                process.kill()
                process.wait()
