"""Compose の初回起動に必要なディレクトリと設定を公開レシピから用意する。"""

import json
import os
from pathlib import Path
import re
import secrets
import tempfile


def password(variable, minimum, maximum):
    value = os.environ.get(variable, "")
    if not minimum <= len(value) <= maximum or not re.fullmatch(r"[a-zA-Z0-9_-]*", value):
        raise SystemExit(f"{variable} は半角英数字、_、- の {minimum}〜{maximum} 文字で指定してください")
    return value


def main():
    recipe = json.loads(Path("/recipe.json").read_text())["localServer"]
    os.chdir("/data")
    files = {Path(path): text for path, text in recipe.get("files", {}).items()}
    directories = {path.parent for path in files}
    directories.update(Path(m["source"]) for m in recipe["mounts"] if Path(m["source"]) not in files)
    directories.update(parent for path in tuple(directories) for parent in path.parents)
    for directory in sorted(directories - {Path(".")}):
        directory.mkdir(exist_ok=True)
        os.chown(directory, 1000, 1000)

    pending = {path: text for path, text in files.items() if not path.is_file()}
    if not pending and not recipe.get("requirePassword"):
        return
    join_password = password("SERVER_PASSWORD", 5 if recipe.get("requirePassword") else 0, 32)
    for path, template in pending.items():
        text = template.replace("{password}", join_password)
        if "{adminPassword}" in text:
            admin = password("ADMIN_PASSWORD", 16, 64) if os.environ.get("ADMIN_PASSWORD") else secrets.token_hex(16)
            text = text.replace("{adminPassword}", admin)
        with tempfile.NamedTemporaryFile(mode="w", dir=path.parent, delete=False, encoding="utf-8") as tmp:
            try:
                tmp.write(text)
                tmp.flush()
                os.fchown(tmp.fileno(), 1000, 1000)
                os.replace(tmp.name, path)
            finally:
                Path(tmp.name).unlink(missing_ok=True)


if __name__ == "__main__":
    main()
