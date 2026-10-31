#!/usr/bin/env python3
"""把技能目录打包成可分发、可直接解压安装的 .skill 文件。

包内只放宿主运行时会读取的文件：
    <name>/SKILL.md
    <name>/references/...
    <name>/agents/...
    <name>/assets/...
    <name>/scripts/...

README.md、install.sh、tools/、dist/ 属于仓库维护文件，不进入 .skill。

用法:
    python3 tools/package.py .
    python3 tools/package.py . --output dist/error-log-learning-doc.skill
"""

from __future__ import annotations

import argparse
import sys
import zipfile
from pathlib import Path

# 允许从 tools/ 目录直接导入同目录的 validate.py
sys.path.insert(0, str(Path(__file__).resolve().parent))
from validate import validate  # noqa: E402

RUNTIME_DIRS = ("references", "agents", "assets", "scripts")


def collect_files(skill_dir: Path) -> list:
    files = [skill_dir / "SKILL.md"]
    for directory in RUNTIME_DIRS:
        root = skill_dir / directory
        if not root.is_dir():
            continue
        files.extend(sorted(path for path in root.rglob("*") if path.is_file()))
    # 去重并保持稳定顺序，避免同一文件因大小写/符号链接被写两次
    unique = {}
    for path in files:
        unique[path.relative_to(skill_dir).as_posix()] = path
    return [unique[key] for key in sorted(unique)]


def display_path(path: Path) -> str:
    try:
        return str(path.relative_to(Path.cwd()))
    except ValueError:
        return str(path)


def main() -> int:
    parser = argparse.ArgumentParser(description="把 Agent Skills 技能打包为 .skill")
    parser.add_argument("skill_dir", nargs="?", default=".", help="技能目录，默认当前目录")
    parser.add_argument("-o", "--output", help="输出文件；默认 <skill>/dist/<name>.skill")
    args = parser.parse_args()

    skill_dir = Path(args.skill_dir).resolve()
    report = validate(skill_dir, require_dir_name=False)
    if not report["ok"]:
        print("无法打包：技能目录未通过校验", file=sys.stderr)
        for error in report["errors"]:
            print("  - {}".format(error), file=sys.stderr)
        return 1

    name = str(report["name"])
    output = Path(args.output).expanduser() if args.output else skill_dir / "dist" / (name + ".skill")
    if not output.is_absolute():
        output = Path.cwd() / output
    output.parent.mkdir(parents=True, exist_ok=True)

    files = collect_files(skill_dir)
    with zipfile.ZipFile(output, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=9) as archive:
        for path in files:
            arcname = "{}/{}".format(name, path.relative_to(skill_dir).as_posix())
            archive.write(path, arcname)

    size_kib = output.stat().st_size / 1024.0
    print("已生成 {}".format(display_path(output)))
    print("  大小: {:.1f} KiB".format(size_kib))
    print("  文件: {} 个".format(len(files)))
    for path in files:
        print("    {}".format(path.relative_to(skill_dir).as_posix()))
    return 0


if __name__ == "__main__":
    sys.exit(main())
