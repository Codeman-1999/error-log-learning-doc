#!/usr/bin/env python3
"""检查一个技能目录能否被 Claude Code / DSH / DST / Codex / OpenCode 读取。

校验的是五个宿主共同的硬约定，不依赖 PyYAML，Python 3.8+ 可直接运行：

- SKILL.md 存在、UTF-8 无 BOM、有 YAML frontmatter
- name 必填、kebab-case、1..64 字符、与目录名一致
- description 必填、1..1024 字符
- 正文非空
- 正文中指向 references/ agents/ assets/ scripts/ 的相对链接真实存在

用法:
    python3 tools/validate.py .
    python3 tools/validate.py path/to/skill --json
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path
from typing import Dict, List, Optional, Tuple

NAME_RE = re.compile(r"^[a-z0-9]+(?:-[a-z0-9]+)*$")
LINK_RE = re.compile(r"\]\(\s*([^)\s]+)(?:\s+[\"'][^\"']*[\"'])?\s*\)")
RESOURCE_PREFIXES = ("references/", "agents/", "assets/", "scripts/")
SKIP_PREFIXES = ("http://", "https://", "mailto:", "data:", "#", "/")


def strip_quotes(value: str) -> str:
    value = value.strip()
    if len(value) >= 2 and value[0] == value[-1] and value[0] in ("'", '"'):
        return value[1:-1]
    return value


def read_text(path: Path) -> str:
    data = path.read_bytes()
    if data.startswith(b"\xef\xbb\xbf"):
        raise ValueError("文件带 UTF-8 BOM，部分宿主会解析失败")
    try:
        return data.decode("utf-8")
    except UnicodeDecodeError as exc:
        raise ValueError("不是有效的 UTF-8: {}".format(exc)) from exc


def split_frontmatter(text: str) -> Tuple[str, str]:
    lines = text.splitlines()
    if not lines or lines[0].strip() != "---":
        raise ValueError("第一行必须是 YAML frontmatter 的 `---`")
    closing = None
    for index in range(1, len(lines)):
        line = lines[index]
        if line.strip() in ("---", "...") and not line[:1].isspace():
            closing = index
            break
    if closing is None:
        raise ValueError("找不到 frontmatter 的结束标记 `---`")
    return "\n".join(lines[1:closing]), "\n".join(lines[closing + 1 :])


def parse_scalar(frontmatter: str, key: str) -> Optional[str]:
    pattern = re.compile(r"^{}:(.*)$".format(re.escape(key)))
    lines = frontmatter.splitlines()
    for index, line in enumerate(lines):
        match = pattern.match(line)
        if not match:
            continue
        raw = match.group(1).strip()
        if raw in ("|", ">", "|-", ">-", "|+", ">+"):
            block: List[str] = []
            for follow in lines[index + 1 :]:
                if follow.startswith((" ", "\t")):
                    block.append(follow.strip())
                elif follow.strip() == "":
                    block.append("")
                else:
                    break
            return " ".join(part for part in block if part).strip()
        return strip_quotes(raw)
    return None


def extract_resource_links(body: str) -> List[str]:
    links: List[str] = []
    seen = set()
    for match in LINK_RE.finditer(body):
        target = match.group(1).strip().strip("<>")
        if not target or any(char in target for char in "<>{}*"):
            continue
        if target.startswith(SKIP_PREFIXES):
            continue
        target = target.split("#", 1)[0].split("?", 1)[0].strip()
        if target.startswith("./"):
            target = target[2:]
        if not target.startswith(RESOURCE_PREFIXES):
            continue
        if target not in seen:
            seen.add(target)
            links.append(target)
    return links


def validate(skill_dir: Path, require_dir_name: bool = True) -> Dict[str, object]:
    skill_dir = skill_dir.resolve()
    errors: List[str] = []
    warnings: List[str] = []
    resources: List[str] = []
    report: Dict[str, object] = {
        "ok": False,
        "skill_dir": str(skill_dir),
        "name": None,
        "description_length": 0,
        "errors": errors,
        "warnings": warnings,
        "resources": resources,
    }

    skill_md = skill_dir / "SKILL.md"
    if not skill_md.is_file():
        errors.append("找不到 {}".format(skill_md))
        return report

    try:
        text = read_text(skill_md)
        frontmatter, body = split_frontmatter(text)
    except ValueError as exc:
        errors.append(str(exc))
        return report

    if "\t" in frontmatter:
        errors.append("frontmatter 含制表符；YAML 缩进请使用空格")

    name = parse_scalar(frontmatter, "name")
    description = parse_scalar(frontmatter, "description")
    report["name"] = name
    report["description_length"] = len(description) if description else 0

    if not name:
        errors.append("frontmatter 缺少 name")
    else:
        if len(name) > 64:
            errors.append("name 超过 64 字符: {}".format(len(name)))
        if not NAME_RE.match(name):
            errors.append(
                "name 必须是小写字母/数字与单个连字符组成的 kebab-case: {!r}".format(name)
            )
        if require_dir_name and skill_dir.name != name:
            errors.append(
                "name 与目录名不一致: name={!r}, 目录={!r}".format(name, skill_dir.name)
            )

    if not description:
        errors.append("frontmatter 缺少 description")
    elif len(description) > 1024:
        errors.append("description 超过 1024 字符: {}".format(len(description)))

    if not body.strip():
        errors.append("SKILL.md 正文为空")

    for target in extract_resource_links(body):
        candidate = skill_dir / target
        if not candidate.exists():
            errors.append("正文链接指向的文件不存在: {}".format(target))
            continue
        try:
            candidate.resolve().relative_to(skill_dir)
        except ValueError:
            errors.append("正文链接指向技能目录之外: {}".format(target))
            continue
        resources.append(target)

    line_count = len(text.splitlines())
    if line_count > 500:
        warnings.append(
            "SKILL.md 有 {} 行，超过 500 行；考虑把细节移到 references/".format(line_count)
        )

    openai_yaml = skill_dir / "agents" / "openai.yaml"
    if openai_yaml.is_file():
        try:
            yaml_text = read_text(openai_yaml)
        except ValueError as exc:
            errors.append("agents/openai.yaml: {}".format(exc))
        else:
            if "interface:" not in yaml_text:
                warnings.append("agents/openai.yaml 缺少 interface 段，Codex 界面元数据可能不完整")
            if name and "$" + name not in yaml_text:
                warnings.append(
                    "agents/openai.yaml 的 default_prompt 未提及 ${}，显式调用提示可能不完整".format(
                        name
                    )
                )

    report["ok"] = not errors
    return report


def print_human(report: Dict[str, object]) -> None:
    name = report.get("name") or Path(str(report["skill_dir"])).name
    if report["ok"]:
        print("校验通过: {}".format(name))
        print("  目录: {}".format(report["skill_dir"]))
        print("  description: {} 字符".format(report["description_length"]))
        if report["resources"]:
            print("  本地资源链接: {} 个，均存在".format(len(report["resources"])))
            for target in report["resources"]:
                print("    - {}".format(target))
        else:
            print("  本地资源链接: 无")
    else:
        print("校验失败: {}".format(name))
        for error in report["errors"]:
            print("  - {}".format(error))

    for warning in report["warnings"]:
        print("  提示: {}".format(warning))


def main() -> int:
    parser = argparse.ArgumentParser(
        description="校验 Agent Skills 技能目录的可移植性（Claude Code / DSH / DST / Codex / OpenCode）"
    )
    parser.add_argument("skill_dir", nargs="?", default=".", help="技能目录，默认当前目录")
    parser.add_argument("--json", action="store_true", help="输出 JSON，便于接入 CI")
    parser.add_argument(
        "--allow-dir-name-mismatch",
        action="store_true",
        help="源目录可能被重命名（例如 GitHub zip 的 -main 后缀）；跳过 name 与目录名一致性检查",
    )
    args = parser.parse_args()

    report = validate(
        Path(args.skill_dir),
        require_dir_name=not args.allow_dir_name_mismatch,
    )
    if args.json:
        print(json.dumps(report, ensure_ascii=False, indent=2))
    else:
        print_human(report)
    return 0 if report["ok"] else 1


if __name__ == "__main__":
    sys.exit(main())
