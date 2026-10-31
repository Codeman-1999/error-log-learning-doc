#!/bin/sh
# 把 error-log-learning-doc 安装到 Claude Code / DSH / DST / Codex CLI / OpenCode。
#
# 五个宿主都按 Agent Skills 约定读取同一份 SKILL.md，差别只在技能根目录：
#   Claude Code : ~/.claude/skills
#   DSH         : ~/.dsh/skills（也读 ~/.agents/skills）
#   DST         : 复用 DSH 的技能目录（dst 是 dsh-tui 启动器）
#   Codex CLI   : ~/.agents/skills（仓库内为 <repo>/.agents/skills）
#   OpenCode    : ~/.config/opencode/skills（也自动读 ~/.claude 与 ~/.agents）
#
# 默认 shared 布局只写两个目录：~/.claude/skills 与 ~/.agents/skills，
# 两份副本即可覆盖五个工具。需要各工具官方主目录时用 --layout native。

set -eu

SKILL_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd -P)
SKILL_NAME=error-log-learning-doc

TOOLS=""
SCOPE=user
LAYOUT=shared
MODE=copy
DRY_RUN=0
FORCE=0
DEST_OVERRIDE=""
SEEN_FILE=""

usage() {
	cat <<'EOF'
用法: ./install.sh [选项]

  -t, --tool <name>     目标工具，可重复：claude dsh dst codex opencode all
                        默认 all。多个工具落到同一目录时只装一次。
  -s, --scope <s>       user（默认）或 project
      --layout <l>      shared（默认）或 native
                        shared: claude -> ~/.claude/skills
                                dsh/dst/codex/opencode -> ~/.agents/skills
                        native: 各工具使用官方主目录（见 --list）
  -m, --mode <m>        copy（默认）或 link
  --dest <dir>          只装到这一个技能根目录：<dir>/<name>
                        注意 <dir> 是 skills 目录本身，不是它的父目录。
  -n, --dry-run         只打印动作，不写目标目录
  -f, --force           目标已存在时先备份，再覆盖
  -l, --list            打印各工具的目录对照表
  -h, --help            显示本帮助

示例:
  ./install.sh -n                          # 先看会写哪些目录
  ./install.sh                             # 装到五工具都能读到的两个目录
  ./install.sh -t claude -t codex          # 只准备 Claude Code 和 Codex
  ./install.sh -s project                  # 装进当前 git 仓库，随代码提交
  ./install.sh --layout native             # 各工具使用官方主目录
  ./install.sh -m link                     # 软链回本仓库，改一份即生效
  ./install.sh --dest ~/.agents/skills     # 手动指定技能根目录
EOF
}

list_targets() {
	cat <<'EOF'
共享布局（默认，2 份副本覆盖 5 个工具）
  工具        用户级目录                         项目级目录
  claude      ~/.claude/skills/<name>            <repo>/.claude/skills/<name>
  dsh         ~/.agents/skills/<name>            <repo>/.agents/skills/<name>
  dst         同 dsh                             同 dsh
  codex       ~/.agents/skills/<name>            <repo>/.agents/skills/<name>
  opencode    ~/.agents/skills/<name>            <repo>/.agents/skills/<name>

原生布局（--layout native，各工具官方主目录）
  claude      ~/.claude/skills/<name>            <repo>/.claude/skills/<name>
  dsh         ~/.dsh/skills/<name>               <repo>/.dsh/skills/<name>
  dst         ~/.dsh/skills/<name>               <repo>/.dsh/skills/<name>
  codex       ~/.agents/skills/<name>            <repo>/.agents/skills/<name>
  opencode    ~/.config/opencode/skills/<name>   <repo>/.opencode/skills/<name>

说明:
  · Claude Code 只读自己的 ~/.claude/skills；DSH / Codex / OpenCode 都读
    ~/.agents/skills，所以默认布局只需要两份副本。
  · DST 是 dsh-tui 启动器，技能由底层 dsh 提供，目录与 dsh 相同。
  · Codex 旧版曾使用 $CODEX_HOME/skills 并需要 [features] skills = true；
    当前版本读取 ~/.agents/skills。旧版可用 --dest 手动指定。
  · 项目级安装以 git 仓库根目录为准；不在 git 仓库时使用当前目录。
EOF
}

die() { printf '错误: %s\n' "$*" >&2; exit 1; }
warn() { printf '提示: %s\n' "$*" >&2; }

cleanup() {
	if [ -n "$SEEN_FILE" ]; then
		rm -f "$SEEN_FILE"
	fi
}
trap cleanup 0
trap 'cleanup; exit 130' 1 2
trap 'cleanup; exit 143' 15

project_root() {
	if command -v git >/dev/null 2>&1; then
		top=$(git rev-parse --show-toplevel 2>/dev/null || true)
		if [ -n "$top" ]; then
			printf '%s\n' "$top"
			return 0
		fi
	fi
	printf '%s\n' "$PWD"
}

# root_for <tool> <scope> <layout>
root_for() {
	tool=$1
	scope=$2
	layout=$3

	case "$scope" in
	user)
		case "$tool:$layout" in
		claude:*)
			printf '%s\n' "${CLAUDE_CONFIG_DIR:-$HOME/.claude}/skills"
			;;
		dsh:shared | dst:shared | codex:shared | opencode:shared)
			printf '%s\n' "$HOME/.agents/skills"
			;;
		dsh:native | dst:native)
			printf '%s\n' "${DSH_HOME:-$HOME/.dsh}/skills"
			;;
		codex:native)
			printf '%s\n' "$HOME/.agents/skills"
			;;
		opencode:native)
			printf '%s\n' "${XDG_CONFIG_HOME:-$HOME/.config}/opencode/skills"
			;;
		*)
			die "内部错误: 未处理的用户级目标 $tool/$layout"
			;;
		esac
		;;
	project)
		root=$(project_root)
		case "$tool:$layout" in
		claude:*)
			printf '%s\n' "$root/.claude/skills"
			;;
		dsh:shared | dst:shared | codex:shared | opencode:shared)
			printf '%s\n' "$root/.agents/skills"
			;;
		dsh:native | dst:native)
			printf '%s\n' "$root/.dsh/skills"
			;;
		codex:native)
			printf '%s\n' "$root/.agents/skills"
			;;
		opencode:native)
			printf '%s\n' "$root/.opencode/skills"
			;;
		*)
			die "内部错误: 未处理的项目级目标 $tool/$layout"
			;;
		esac
		;;
	*)
		die "内部错误: 未知范围 $scope"
		;;
	esac
}

preflight() {
	[ -f "$SKILL_DIR/SKILL.md" ] || die "找不到 $SKILL_DIR/SKILL.md"

	if command -v python3 >/dev/null 2>&1; then
		if [ -f "$SKILL_DIR/tools/validate.py" ]; then
			if ! python3 "$SKILL_DIR/tools/validate.py" --allow-dir-name-mismatch "$SKILL_DIR" >/dev/null 2>&1; then
				printf '错误: SKILL.md 未通过可移植性校验。先运行：\n' >&2
				printf '  python3 %s/tools/validate.py --allow-dir-name-mismatch %s\n' "$SKILL_DIR" "$SKILL_DIR" >&2
				exit 1
			fi
		fi
	else
		first=$(sed -n '1p' "$SKILL_DIR/SKILL.md")
		[ "$first" = "---" ] || die "SKILL.md 缺少 YAML frontmatter"
		if ! grep -Eq "^name:[[:space:]]*\"?$SKILL_NAME\"?[[:space:]]*$" "$SKILL_DIR/SKILL.md"; then
			warn "未能在 SKILL.md 中确认 name: $SKILL_NAME（缺少 python3，跳过完整校验）"
		fi
	fi
}

copy_payload() {
	dest=$1
	mkdir -p "$dest"
	cp "$SKILL_DIR/SKILL.md" "$dest/SKILL.md"
	for d in references agents assets scripts; do
		if [ -d "$SKILL_DIR/$d" ]; then
			cp -R "$SKILL_DIR/$d" "$dest/$d"
		fi
	done
}

# install_to <dest> <label>
install_to() {
	dest=$1
	label=$2

	printf '  %-9s -> %s\n' "$label" "$dest"

	if [ -e "$dest" ] || [ -L "$dest" ]; then
		if [ "$FORCE" -eq 1 ]; then
			printf '            已存在，备份后覆盖\n'
		else
			printf '            已存在，跳过（加 --force 覆盖）\n'
		fi
	else
		printf '            新建\n'
	fi

	if [ "$DRY_RUN" -eq 1 ]; then
		return 0
	fi

	if [ -e "$dest" ] || [ -L "$dest" ]; then
		if [ "$FORCE" -eq 0 ]; then
			return 0
		fi
		backup="$dest.bak.$(date +%Y%m%d%H%M%S)"
		while [ -e "$backup" ] || [ -L "$backup" ]; do
			backup="$backup.1"
		done
		mv "$dest" "$backup"
		printf '            备份到 %s\n' "$backup"
	fi

	root=$(dirname "$dest")
	mkdir -p "$root"
	if [ "$MODE" = "link" ]; then
		ln -s "$SKILL_DIR" "$dest"
	else
		copy_payload "$dest"
	fi
}

# install_one <tool>
install_one() {
	tool=$1
	root=$(root_for "$tool" "$SCOPE" "$LAYOUT")
	dest=$root/$SKILL_NAME

	if grep -Fxq "$dest" "$SEEN_FILE" 2>/dev/null; then
		printf '  %-9s 与前面的工具共用 %s，跳过\n' "$tool" "$dest"
		return 0
	fi
	printf '%s\n' "$dest" >> "$SEEN_FILE"
	install_to "$dest" "$tool"
}

# ---- 解析参数 ----
while [ $# -gt 0 ]; do
	case "$1" in
	-t | --tool)
		[ $# -ge 2 ] || die "$1 需要一个参数"
		TOOLS="$TOOLS $2"
		shift 2
		;;
	--tool=*)
		TOOLS="$TOOLS ${1#*=}"
		shift
		;;
	-s | --scope)
		[ $# -ge 2 ] || die "$1 需要一个参数"
		SCOPE=$2
		shift 2
		;;
	--scope=*)
		SCOPE=${1#*=}
		shift
		;;
	--layout)
		[ $# -ge 2 ] || die "$1 需要一个参数"
		LAYOUT=$2
		shift 2
		;;
	--layout=*)
		LAYOUT=${1#*=}
		shift
		;;
	-m | --mode)
		[ $# -ge 2 ] || die "$1 需要一个参数"
		MODE=$2
		shift 2
		;;
	--mode=*)
		MODE=${1#*=}
		shift
		;;
	--dest)
		[ $# -ge 2 ] || die "$1 需要一个参数"
		DEST_OVERRIDE=$2
		shift 2
		;;
	--dest=*)
		DEST_OVERRIDE=${1#*=}
		shift
		;;
	-n | --dry-run)
		DRY_RUN=1
		shift
		;;
	-f | --force)
		FORCE=1
		shift
		;;
	-l | --list)
		list_targets
		exit 0
		;;
	-h | --help)
		usage
		exit 0
		;;
	*)
		usage >&2
		die "未知参数: $1"
		;;
	esac
done

[ -n "${HOME:-}" ] || die "HOME 未设置"
case "$SCOPE" in
user | project) ;;
*) die "--scope 只能是 user 或 project" ;;
esac
case "$LAYOUT" in
shared | native) ;;
*) die "--layout 只能是 shared 或 native" ;;
esac
case "$MODE" in
copy | link) ;;
*) die "--mode 只能是 copy 或 link" ;;
esac

[ -n "$TOOLS" ] || TOOLS=all

EXPANDED=""
add_tool() {
	case " $EXPANDED " in
	*" $1 "*) ;;
	*) EXPANDED="$EXPANDED $1" ;;
	esac
}
for t in $TOOLS; do
	case "$t" in
	all)
		for x in claude dsh dst codex opencode; do
			add_tool "$x"
		done
		;;
	claude | dsh | dst | codex | opencode)
		add_tool "$t"
		;;
	*)
		die "未知工具: $t（可选 claude dsh dst codex opencode all）"
		;;
	esac
done

# ---- 单目录覆盖模式 ----
if [ -n "$DEST_OVERRIDE" ]; then
	case "$DEST_OVERRIDE" in
	"~/"*) DEST_OVERRIDE="$HOME/${DEST_OVERRIDE#\~/}" ;;
	/*) ;;
	*) DEST_OVERRIDE="$PWD/$DEST_OVERRIDE" ;;
	esac
	preflight
	dest="$DEST_OVERRIDE/$SKILL_NAME"
	if [ "$DRY_RUN" -eq 1 ]; then
		printf '[dry-run] '
	fi
	printf '安装 %s（自定义目录，方式: %s）\n' "$SKILL_NAME" "$MODE"
	install_to "$dest" custom
	printf '\n完成。\n'
	exit 0
fi

# ---- 正常安装 ----
preflight
SEEN_FILE=$(mktemp "${TMPDIR:-/tmp}/error-log-learning-doc-seen.XXXXXX") || die "无法创建临时文件"
: > "$SEEN_FILE"

if [ "$DRY_RUN" -eq 1 ]; then
	printf '[dry-run] '
fi
printf '安装 %s（范围: %s，布局: %s，方式: %s）\n' "$SKILL_NAME" "$SCOPE" "$LAYOUT" "$MODE"
if [ "$SCOPE" = "project" ]; then
	printf '项目根目录: %s\n' "$(project_root)"
fi

for t in $EXPANDED; do
	install_one "$t"
done

if [ "$DRY_RUN" -eq 0 ]; then
	printf '\n验证:\n'
	for t in $EXPANDED; do
		case "$t" in
		claude)
			printf '  Claude Code  /skills 菜单，或直接输入 /%s\n' "$SKILL_NAME"
			;;
		dsh)
			printf '  DSH          新会话的技能列表里应出现 %s；也可直接描述任务让它自动调用\n' "$SKILL_NAME"
			;;
		dst)
			printf '  DST          同 DSH（dst 复用 dsh 的技能目录）\n'
			;;
		codex)
			printf '  Codex CLI    /skills 或 $%s；没出现就重启一次\n' "$SKILL_NAME"
			;;
		opencode)
			printf '  OpenCode     opencode debug skill | grep %s\n' "$SKILL_NAME"
			;;
		esac
	done
fi
