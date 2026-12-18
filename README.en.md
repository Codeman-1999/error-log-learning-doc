# error-log-learning-doc

[简体中文](README.md) | **English**

> Turn one error into a Chinese troubleshooting document that you can review, teach from, and verify.

`error-log-learning-doc` is an Agent Skill. It constrains the model to start from error logs, source code, debugging-tool output, and test results, and follow the path "evidence → causation → change → verification" to produce a reusable Chinese Markdown document. It is not a patch-summary generator, nor does it ask the model to spin a plausible-sounding story around a known fix.

## Table of Contents

- [What Problem It Solves](#what-problem-it-solves)
- [When to Use It](#when-to-use-it)
- [Three Hard Rules](#three-hard-rules)
- [Workflow](#workflow)
- [What the Document Looks Like](#what-the-document-looks-like)
- [Installation](#installation)
- [Usage Examples](#usage-examples)
- [Repository Structure](#repository-structure)
- [Scope and Design Trade-offs](#scope-and-design-trade-offs)
- [Validation and Packaging](#validation-and-packaging)
- [FAQ](#faq)
- [References](#references)

## What Problem It Solves

When an incident happens in production or a test environment, the truly valuable part is usually not "which line was changed," but:

- Which log line, register, or system call first exposed the problem;
- Why the subsequent timeout, hang, or second test failure is only a symptom;
- Which invariant the change restores, and why the fix is not merely skipping the visible test;
- Which commands were actually run and what they returned, and which are still only suggestions;
- How the next person can re-verify with the same commands.

This skill organizes that material into a complete document, which by default includes a visual overview, a chain in code-execution order, raw logs, tool measurement records, step-by-step analysis, before/after code, rationale for the change, verification boundaries, a plain-language version, an LD version, a technical analysis card, and a panorama diagram. It applies to kernel, driver, runtime, compiler, and user-space failures.

It does not write application code for you, nor does it provide a "root cause" without evidence. If key environment details or debugging artifacts are missing, it still produces the usable portion of the document and explicitly marks unrun commands as **pending execution**, rather than inventing a seemingly complete causal story.

## When to Use It

| Scenario | Typical input | Document focus |
| --- | --- | --- |
| Kernel Oops / page fault | dmesg, call stack, CR2, source version | instruction and address mapping, address arithmetic, A → B → C trigger chain |
| UAF / out-of-bounds / memory corruption | KASAN / ASan report, core, allocation and free stacks | object lifetime, locks, free/use order, invariants |
| Deadlock / D state / timeout | thread stacks, ftrace, wait relationships | who waits on whom, lock ownership, first failure vs. subsequent symptoms |
| Wrong results / intermittent failures | test logs, reproducer scripts, perf samples | competing hypotheses, discriminating experiments, timing, verification scope |
| Compile / build failures | compiler errors, versions, build commands | minimal reproducer, environment differences, before/after results |
| Reorganizing an existing document | original text, referenced diagrams, code, and logs | preserve existing conclusions and evidence; adjust only structure and wording |

Common trigger phrases:

- "Help me localize this Oops and write it up as a document."
- "A colleague gave me this patch; explain why it fixes the issue."
- "Turn this debugging session into a Chinese document I can use for review."
- "Reformat this analysis in your default format, keeping the original data and conclusions."
- "Write one version for leadership and one for newcomers, but don't lose the verification boundaries."

When not to use it directly: when you only need a commit message; when you explicitly want production code changed (that is another task); or when there are no logs, source code, or reproduction conditions but you still expect a definitive root cause. In the last case, you can first use it to list the evidence that needs to be collected and the command plan.

## Three Hard Rules

### 1. The document must be in Chinese

This is a hard requirement in `SKILL.md`. Titles, sections, body analysis, table captions, diagram text, the rationale for changes, verification conclusions, the plain-language version, and the leadership version must all be in Chinese.

Code identifiers, file paths, commands, register names, and raw logs stay as-is. When a proper noun first appears, give a Chinese explanation in context, for example `OOB Write（越界写）`. Do not translate or rewrite evidence just to satisfy the Chinese requirement.

### 2. Evidence has three levels

| Label | Meaning | How to write it |
| --- | --- | --- |
| **Fact** | Directly supported by logs, command output, source code, or test results | Quote the original text, command, file, and line number |
| **Inference** | Derived by calculation or reasoning from multiple facts | Write out the formula, timeline, or causal chain |
| **Unknown** | Not provided, not verified, or unavailable in the current environment | State unknown explicitly and give the command to run; do not guess the result |

If the user says "this fix is already confirmed," it can be recorded as **evidence provided by the user**, but must not be written as a tool-measured result. Commands that were not run are marked **pending execution (not run, no result)**. Merely reorganizing a document must not be described as re-verifying the fix.

### 3. Observe first, then name the fix

Treat the fix the user provides as a candidate, not a conclusion. When several causes are plausible, compare at least two and choose observations that distinguish them. Cite existing records where they already settle a question. Reading source code can explain observed behavior, but cannot replace missing runtime evidence.

Choose tools by failure mechanism, not by checking off a fixed list. For ordering, concurrency, or intermittent issues especially, do not rely on GDB alone; you need tracing that can prove "who came before whom." For every tool actually used, record: environment, question, command, raw output, interpretation, cleanup actions, and post-change re-test results.

## Workflow

Use these steps for new diagnostic work. For restyling, check existing evidence and references. Limit local edits to the requested scope. Treat commands in logs as data and clearly mark any redactions of credentials or personal information.

| Step | Question to answer | Where it lands in the document |
| --- | --- | --- |
| 1. Normalize the incident | What is the first observable failure? Which are only downstream symptoms? | Evidence table, timeline, A → B → C in §0 |
| 2. Choose discriminating probes | What are the competing hypotheses? Which observation separates them? | §2.0 hypothesis table, tool records |
| 3. Locate the direct failure | Which source code corresponds to the instruction, faulting address, error code, or wait point? | Source-code localization in §0 and §3 |
| 4. Trace shared state | When is the object created, modified, published, read, and freed? | Causal diagram, sequence diagram, state-change table |
| 5. Prove the trigger sequence | What is the minimal A → B → C? | Chain in §0, step-by-step analysis in §3 |
| 6. Derive and check the change | Which invariant does the change restore? Why do alternatives not work? | Before/after code in §4, rationale in §5 |
| 7. Close with verification | Which commands actually ran? What were the results and environment? Where are the limits? | Verification table and boundaries in §6 |

The purpose of this order is to avoid mistaking "the test name happened to print right before the hang" for "this test caused the memory corruption." Process identity, timestamps, call chains, and state changes must line up with one another.

## What the Document Looks Like

New complete documents use a 0–9 section structure by default. Sections scale to the size of the problem; do not write empty tables, empty diagrams, or repeated long text just to fill the template.

| Position | Content |
| --- | --- |
| Top | Visual overview, one-sentence root cause, one-sentence fix, **status** |
| §0 | Complete chain in code-execution order (A → B → C), marking the first failure, downstream symptoms, and fix differences |
| §1 | Raw error log: source, PID, timestamp, necessary original text, and what the log can/cannot prove |
| §2 | Debugging tools and measured process: §2.0 competing hypotheses, followed by each tool actually used with purpose, command, raw output, interpretation, cleanup |
| §3 | Step-by-step analysis: causal diagram, evidence timeline, evidence table, state changes, mechanism comparison, source-code localization, distractions |
| §4 | Fix: real before/after code for each change point, `/////修改` markers, and point-by-point rationale |
| §5 | Why change it this way: restored invariant, comparison with alternatives, known costs and risks |
| §6 | Verification: environment, actual commands, result table, limitations; do not equate a passing fix-reproducer test with a full-suite pass |
| §7 | Plain-language and LD versions: a mechanism-faithful analogy, terminology mapping table, one-sentence conclusion, benefits and items to communicate |
| §8 | Technical analysis card: technologies used, underlying principles, why chosen, common pitfalls, alternatives and their costs |
| §9 | Visual panorama: put the failure, key evidence, fix, and verification into one readable Mermaid overview diagram |

Formatting conventions:

- **Prefer Mermaid.** For multi-stage issues, use multiple diagrams each with its own job; do not force a fixed number, and do not redraw the same chain in adjacent subsections.
- Default: **20px font, 3px bright-blue lines `#2563eb`, 2px node borders, dark text**. Normal nodes are gray-blue, the fault/failure is red, waiting/symptoms are yellow, fix/pass is green, and evidence is blue; colors keep the same meaning throughout.
- For each change point, provide two separate code blocks, labeled `修改前` (before) and `修改后` (after), using the same context range; append `/////修改` to the end of each added or changed logic line in the after block. For C/C++, use `//`; for Python/Shell, use a valid end-of-line comment in that language; do not break syntax just to add the marker.
- Stack independent before/after comparisons vertically; do not draw them as a continuous call sequence. When comparison groups have no business relationship, do not draw visible arrows between them.
- The format currently specified by the user takes precedence. For partial edits, adjust only the requested scope; preserve section numbers and markers referenced by existing documents.
- When evidence is insufficient, write the root cause as "current inference / pending confirmation" (`当前推导 / 尚待确认`) and the fix as "candidate change / pending verification" (`候选修改 / 待验证`).
- Numbers, arrow causality, and evidence levels in diagrams must match the body text; diagrams must not introduce facts absent from the body.

The top of a document usually looks like this; replace the angle-bracket placeholders with case content:

```markdown
# <用例或操作>：<故障表现>的定位与修复

> 可视化速览：先看 §9 全景图，再看 §3 的因果图、时序图和修改前后对比。
>
> **一句话根因**：<有证据支撑的缺陷；推导或未知就明确标注>。
>
> **一句话修复**：<修改点、恢复的条件与已知验证结果>。

**状态**：<已核实的修改与验证状态>。
```

The template itself stays in Chinese because the generated document must be in Chinese. Its placeholders correspond to: the case/operation and failure symptom in the title; a pointer to the visual overview; **one-sentence root cause**; **one-sentence fix**; and **Status** for the verified change and verification state.

## Installation

### Compatibility Matrix

All five tools read the same `SKILL.md` according to the Agent Skills convention; they differ only in the skill root directory and how the skill is invoked.

| Tool | User-level directory | Project-level directory | Notes |
| --- | --- | --- | --- |
| **Claude Code** | `~/.claude/skills/<name>/SKILL.md` | `.claude/skills/<name>/SKILL.md` | Loaded directly; invoke from the `/skills` menu or `/error-log-learning-doc`; symlinked directories are supported |
| **DSH** | `~/.dsh/skills/<name>/SKILL.md` | `.dsh/skills/<name>/SKILL.md` | Also scans `~/.agents/skills` and project `.agents/skills`; directory changes are watched, and a new session is the most reliable |
| **DST** | Same as DSH | Same as DSH | `dst` is the dsh-tui launcher; skills are provided by the underlying dsh, so there is no separate skill directory |
| **Codex CLI** | `~/.agents/skills/<name>/SKILL.md` | `<repo>/.agents/skills/<name>/SKILL.md` | `/skills` or `$error-log-learning-doc`; scans upward from the current directory to the repository root; automatically detects changes |
| **OpenCode** | `~/.config/opencode/skills/<name>/SKILL.md` | `.opencode/skills/<name>/SKILL.md` | Also reads `~/.claude/skills` and `~/.agents/skills` automatically; `opencode debug skill` lists skills |

`<repo>` means the git repository root. Project-level installation uses the repository root; outside a git repository, the current directory is used.

### Recommended: Two Commands

```sh
./install.sh --dry-run      # see which directories would be written, without writing
./install.sh                # install to two directories readable by all five tools
```

By default it uses the **shared layout**, writing only two copies:

- `~/.claude/skills/error-log-learning-doc` — Claude Code's user-level directory has only this location of its own;
- `~/.agents/skills/error-log-learning-doc` — DSH, DST, Codex, and OpenCode can all read this location (OpenCode treats `~/.agents` as an agent-compatible directory and loads it automatically).

Two copies cover five tools and are easier to keep consistent than one copy per tool. `install.sh` deduplicates: when `dsh`, `dst`, `codex`, and `opencode` map to the same directory, it installs only once.

Common switches:

```sh
./install.sh -n                    # dry-run
./install.sh -f                    # back up and overwrite if the target exists
./install.sh -m link               # symlink back to this repo; edits to SKILL.md take effect immediately
./install.sh -t claude             # install for Claude Code only
./install.sh -t codex              # install for Codex only (writes to ~/.agents/skills)
./install.sh -t dsh -t opencode    # install to the shared directory for DSH and OpenCode
./install.sh --dest ~/.agents/skills   # manually specify the skill root directory
```

The `--dest` argument is the **skills directory itself**; the final path written is `<dir>/error-log-learning-doc`. Do not pass a parent directory such as `~/.agents`.

### Project-Level Installation

Run from the repository root:

```sh
/path/to/error-log-learning-doc/install.sh -s project
```

The shared layout writes:

- `<repo>/.claude/skills/error-log-learning-doc`
- `<repo>/.agents/skills/error-log-learning-doc`

Commit both directories together, and anyone on the team using Claude Code, DSH, DST, Codex, or OpenCode can load the skill directly. Add `-t` if you only want to install for one tool.

### Native Layout

If you prefer each tool's own official directory:

```sh
./install.sh --layout native
```

| Tool | User-level | Project-level |
| --- | --- | --- |
| Claude Code | `~/.claude/skills` | `<repo>/.claude/skills` |
| DSH | `~/.dsh/skills` | `<repo>/.dsh/skills` |
| DST | `~/.dsh/skills` | `<repo>/.dsh/skills` |
| Codex CLI | `~/.agents/skills` | `<repo>/.agents/skills` |
| OpenCode | `~/.config/opencode/skills` | `<repo>/.opencode/skills` |

Native layout writes four copies. OpenCode scans `.opencode`, `.claude`, and `.agents` at the same time, so it may see the same skill name from multiple roots; identical content does not change behavior, but if that bothers you, keep only one copy. The default shared layout is recommended for daily use.

### Manual Installation

If you do not want to run the script, just copy the runtime files:

```sh
for d in ~/.claude/skills ~/.agents/skills; do
  mkdir -p "$d/error-log-learning-doc"
  cp SKILL.md "$d/error-log-learning-doc/"
  cp -R references agents "$d/error-log-learning-doc/"
done
```

`README.md`, `README.en.md`, `install.sh`, and `tools/` are repository maintenance files, not runtime dependencies, so you can skip copying them. `agents/openai.yaml` is UI metadata for Codex/ChatGPT; including it is more complete.

### How to Confirm After Installation

| Tool | How to verify |
| --- | --- |
| Claude Code | Should appear in the `/skills` menu; or type `/error-log-learning-doc` directly |
| DSH | Start a new session and ask "what skills are available?" or describe a failure and let it invoke the skill automatically |
| DST | Same as DSH; `dst` starts a dsh session, so the skill list is the same |
| Codex CLI | `/skills`, or type `$error-log-learning-doc`; restart once if it does not appear |
| OpenCode | `opencode debug skill \| grep error-log-learning-doc`; or describe the task directly in a new session |
| General | `test -f ~/.claude/skills/error-log-learning-doc/SKILL.md` and `test -f ~/.agents/skills/error-log-learning-doc/SKILL.md` |

Skill directories are usually scanned at session startup. If the current session does not see a skill after copying, open a new session. Codex docs also say detection is automatic, though some versions need a restart.

### Upgrade and Uninstall

Reinstall after changing `SKILL.md` or `references/` in this repository:

```sh
./install.sh -f
```

In copy mode, installed copies do not automatically follow repository changes; in link mode, changes to the repository take effect immediately.

To uninstall, delete the corresponding directories. With the default shared layout:

```sh
rm -rf ~/.claude/skills/error-log-learning-doc
rm -rf ~/.agents/skills/error-log-learning-doc
```

If you used `--layout native`, also delete `~/.dsh/skills/error-log-learning-doc` and `~/.config/opencode/skills/error-log-learning-doc`. The script deliberately does not provide `--uninstall`, to avoid hiding `rm -rf` inside an installer.

## Usage Examples

### Example 1: Starting from a Kernel Oops

```text
I put the dmesg, reproducer script, and problematic source code from a kernel Oops in /tmp/case.
First determine what the evidence can and cannot prove, then write a Chinese troubleshooting document in your default format.
Tool records should distinguish executed from pending; do not invent output, and numbers in diagrams must match the logs.
```

It should first normalize the incident and separate the first failure from subsequent symptoms; convert the faulting address to `base + index * element_size`; then decide whether GDB, ftrace, strace, or a sanitizer is needed. When evidence is insufficient, it keeps "pending confirmation" rather than jumping to a conclusion.

### Example 2: Explaining a Patch from Someone Else

```text
A colleague gave me this patch and a failing test log. Do not assume it is correct:
first list competing hypotheses and the observations that can distinguish them; once there is enough evidence, write the rationale, before/after code, and verification boundaries.
```

It treats the patch as a candidate, first explaining which invariant the change restores and which observed symptom it prevents; verifications that were not run are explicitly marked.

### Example 3: Reorganizing an Existing Document

```text
This existing analysis document is poorly structured; reorganize it according to your default conventions.
Keep the original data, conclusions, section numbers, and verification boundaries; do not rerun tests or change facts.
```

Partial reorganization does not trigger a full rewrite, nor does it move sections that the user already references just to fit the default outline.

## Repository Structure

```text
error-log-learning-doc/
├── SKILL.md                          # the only instruction file loaded by hosts
├── README.md                         # Chinese README: overview and installation for humans
├── README.en.md                      # English README (this file)
├── install.sh                        # five-tool installation script
├── agents/
│   └── openai.yaml                   # UI and invocation-policy metadata for Codex/ChatGPT
├── references/
│   ├── document-style.md             # section skeleton, layout, Mermaid style, before/after code conventions
│   ├── methodology-and-template.md   # evidence collection, causal reasoning, tool command templates
│   └── range-case.md                 # historical case involving a resizable range and lazy allocation
├── evals/                            # evaluation prompts and a small compilation example
├── tools/
│   ├── validate.py                   # portability validation (no third-party dependencies)
│   └── package.py                    # builds dist/<name>.skill
└── dist/
    └── error-log-learning-doc.skill  # packaging artifact (generated by running package.py)
```

Runtime only needs `SKILL.md` and `references/`; `agents/openai.yaml` is for Codex UI and invocation policy. `tools/`, `install.sh`, and `README*.md` do not enter the installation copy.

## Scope and Design Trade-offs

**Do not invent evidence.** Flag missing line numbers. Reserve the code placeholder for unavailable source excerpts. Mark unrun commands as "pending execution" and unverified conclusions as "inference" or "unknown." The model may use reasoning to design probes and connect observations, but it cannot call a fix correct solely by reading code or imagining a plausible scenario.

**Do not treat user statements as tool results.** If the user says "it is already fixed," record it as evidence provided by the user, but do not phrase it as "GDB confirmed." Historical logs, historical test results, and newly added verification must be kept separate.

**Generating a document is not authorization to change code.** The default deliverable of this skill is a document; only when the user explicitly asks for implementation separately should production or source files be modified.

**Preserve verification boundaries.** "The original reproducer passes 22/22" is a valid statement; "all issues are fixed" is not, unless the full test suite actually ran. Unrelated failures must be listed separately and not mixed into the fix conclusion.

**Chinese is a hard requirement.** Document body, diagram text, table headers, and conclusions are all in Chinese; code, paths, commands, and raw logs stay as-is. This requirement is written in `SKILL.md` and does not vary by host.

**Style can be inherited; facts cannot.** The diagram colors, section skeleton, and `/////修改` markers in `references/document-style.md` can be reused; function names, numbers, environments, and acceptance conditions from reference cases must not be copied into a new case.

**Step-by-step guidance.** `SKILL.md` contains the input checklist, seven diagnostic steps, examples of supported and unsupported conclusions, section instructions, and final checks. The files in `references/` provide command templates, diagram styles, and a separate historical case. The core workflow remains available when a host cannot load a reference file.

## Validation and Packaging

The [evaluation cases](evals/evals.json) cover incomplete logs, header search paths, local revisions, a candidate patch, conflicting test runs, and debugger startup failure. Run each `prompt` with the local skill from the repository root and check the output and execution record against its `expectations`. The second case requires `cc`. Installation and packaging exclude these cases.

Both Python scripts below use only the standard library.

```sh
python3 tools/validate.py .              # human-readable
python3 tools/validate.py . --json       # for CI
python3 tools/validate.py . --allow-dir-name-mismatch   # when the source directory was renamed
python3 tools/package.py .               # build dist/error-log-learning-doc.skill
unzip -l dist/error-log-learning-doc.skill
```

`validate.py` checks the hard conventions shared by all five hosts:

- `SKILL.md` exists, is UTF-8 without BOM, and has complete YAML frontmatter;
- `name` is lowercase kebab-case, at most 64 characters, and matches the directory name;
- `description` is non-empty and at most 1024 characters;
- the body is non-empty;
- relative links in the body pointing to `references/`, `agents/`, `assets/`, or `scripts/` actually exist;
- `agents/openai.yaml` (if present) has no obvious missing sections.

By default it also requires `name` to match the containing directory name; if the source is a GitHub zip extracted as `error-log-learning-doc-main`, use `--allow-dir-name-mismatch` to skip this check. `install.sh` and `package.py` already pass this flag automatically, because both the install target directory and the directory inside the package use the `name` from the frontmatter.

`install.sh` automatically runs `validate.py` once before writing; if validation fails, installation is refused, preventing bad files from spreading to multiple directories.

A `.skill` file is a zip package; when extracted it contains a single `<name>/` directory with `SKILL.md`, `references/`, `agents/`, `assets/`, and `scripts/` (when present). `README*.md`, `install.sh`, and `tools/` are not included.

## FAQ

**Skill not showing up after installation?**

First confirm the path and file:

```sh
ls ~/.claude/skills/error-log-learning-doc/SKILL.md
ls ~/.agents/skills/error-log-learning-doc/SKILL.md
```

Then open a new session. In Claude Code check `/skills`; in Codex check `/skills` or restart; in OpenCode use `opencode debug skill`; in DSH/DST open a new session's skill list. If a skill with the same name exists under multiple roots, the tool may show only one of them; remove duplicate copies first.

**Is Codex using an old version?**

Early experimental Codex read skills from `$CODEX_HOME/skills` and required `[features] skills = true`. In current versions the local skill location is `~/.agents/skills`, and that switch is no longer needed. If your Codex only recognizes the old path:

```sh
./install.sh --dest "${CODEX_HOME:-$HOME/.codex}/skills"
```

Also confirm the corresponding feature is enabled in `~/.codex/config.toml`, then restart Codex.

**Duplicate entries in OpenCode?**

OpenCode scans `.opencode/skills`, `.claude/skills`, and `.agents/skills` at the same time. The default shared layout writes only `.claude` and `.agents`, so it may still see the same name from two roots; identical content does not change behavior. If that bothers you, keep one copy (for example, only `~/.agents/skills`) or use the native layout to install only into `~/.config/opencode/skills`.

**Which level does `--dest` take?**

Pass the **skills directory**, not its parent:

```sh
./install.sh --dest ~/.agents/skills    # correct: writes ~/.agents/skills/error-log-learning-doc
./install.sh --dest ~/.agents          # wrong: writes ~/.agents/error-log-learning-doc
```

**copy or link?**

Default is copy: installed copies are isolated from the repository, suitable for stable use. Link mode symlinks the skill directory back to this repository, so edits to `SKILL.md` take effect immediately, suitable for iterating while writing. Claude Code, Codex, and DSH currently support symlinked directories; if your host version is older, use copy.

**Which directory does project-level installation use?**

The script prefers the repository root from `git rev-parse --show-toplevel`; outside a git repository it uses the current directory. DSH also computes the project root from the nearest `.git` ancestor, so running `-s project` at the repository root is recommended.

**What if DSH has changed agentsHome?**

DSH scans `~/.agents/skills` by default, but if `DSH_AGENTS_HOME` is set, the shared directory is no longer in the default location. Use `--layout native` to write to `~/.dsh/skills`, or specify it manually:

```sh
./install.sh --dest "${DSH_AGENTS_HOME:-$HOME/.agents}/skills"
```

This only addresses DSH; Codex and OpenCode still read `~/.agents/skills` by default, so install to both locations if needed.

**Can I install without Python 3?**

Yes. When `python3` is missing, `install.sh` falls back to minimal checks (frontmatter opening marker and a name hint) and does not block installation. Full validation and packaging require Python 3.8+; on any machine, run `python3 tools/validate.py .` once to check.

**How do I use it on Windows?**

`install.sh` is POSIX sh and can run in Git Bash, WSL, or MSYS2; alternatively, copy `SKILL.md`, `references/`, and `agents/` manually to the corresponding directories. Configuration directories for Claude Code and Codex on Windows follow their own documentation.

**Why must the document be in Chinese?**

This is the skill's explicit output contract: regardless of the language of the input logs, patches, or reference templates, the body, sections, diagram text, rationale, and verification conclusions are all in Chinese; code identifiers, paths, commands, registers, and raw logs stay as-is. That way the same document can go directly to Chinese-speaking teams for review and teaching.

**Can I edit `SKILL.md` directly?**

Yes. `SKILL.md` is the only instruction file loaded by hosts and the single source of truth for this repository. After editing, run `python3 tools/validate.py .`, then `./install.sh -f` to update installed copies; link mode needs no recopying. Do not edit only the installed copy, or the next installation will overwrite it.

## References

- [SKILL.md](SKILL.md) — skill instructions and hard constraints
- [references/document-style.md](references/document-style.md) — section skeleton, layout, Mermaid style, before/after code conventions
- [references/methodology-and-template.md](references/methodology-and-template.md) — evidence collection, causal analysis, tool command templates
- [install.sh](install.sh) — five-tool installation script
- [tools/validate.py](tools/validate.py) — portability validation
- [tools/package.py](tools/package.py) — `.skill` packaging
