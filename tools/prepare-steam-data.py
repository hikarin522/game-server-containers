"""Compose で指定したディレクトリを用意し、初回のみ設定ファイルを作る。"""

import argparse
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
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--settings-file", type=Path)
    parser.add_argument("--require-password", action="store_true")
    parser.add_argument("directories", nargs="*", type=Path)
    args = parser.parse_args()
    os.chdir("/data")
    path = args.settings_file
    directories = set(args.directories)
    if path:
        directories.add(path.parent)
    directories.update(parent for path in tuple(directories) for parent in path.parents)
    for directory in sorted(directories - {Path(".")}):
        directory.mkdir(exist_ok=True)
        os.chown(directory, 1000, 1000)

    create_settings = path is not None and not path.is_file()
    if not create_settings and not args.require_password:
        return
    join_password = password("SERVER_PASSWORD", 5 if args.require_password else 0, 32)
    if not create_settings:
        return
    text = os.environ["SETTINGS_TEMPLATE"].replace("{password}", join_password)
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
