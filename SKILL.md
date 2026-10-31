---
name: error-log-learning-doc
description: Create or revise Chinese troubleshooting documents from error logs and debugging evidence, with visual execution chains, before/after code, reproducible commands, and verification limits.
metadata:
  short-description: Generate evidence-backed error learning docs
---

# Error Log Learning Doc

Use this skill when the user supplies error logs, a proposed or confirmed modification, source/repository context, or test results and wants a document showing how debugging leads to a fix. It applies to kernel, driver, runtime, compiler, and user-space failures.

The output is a reusable learning document, not merely a patch summary. Treat a supplied fix as a candidate to substantiate with tool observations; do not reverse-engineer a convincing story around it. Use reasoning to design probes and connect observations, but do not label a fix correct based only on reading code or thinking through a plausible scenario. Do not invent source lines, register values, commands, outputs, test results, or causal links.

## 默认文档风格与排版

用户指定的默认样式来源是 `/root/code/zixia_3925/(claude)test_cuda_third_part[oversubscription2].md`。生成完整 Markdown 或整体改写时，先读 [references/document-style.md](references/document-style.md)，按其中的章节骨架、图表样式和代码对照规范编写；规范已独立整理，不依赖原文件始终存在。模仿表达方式和排版，不复制该案例的结论、数据、环境或验收条件。

- 默认采用“可视化速览＋一句话根因／修复”，接执行链、日志、工具、逐步分析、修改、理由、验证、白话／LD 版、技术分析卡和全景图。
- 多阶段问题使用多张各有用途的 Mermaid 图；统一 20px 字号、3px 明亮蓝色连线、深色文字及高对比底色。独立的前后对比按上下排列，不画成连续调用。
- 修改方法给出真实代码的“修改前／修改后”对照，在变更行末尾添加文档专用 `/////修改` 标记；语言适配和删除行表示法见风格规范。
- 用户当前指定的格式优先。局部修改只调整请求范围；已有文档被用户引用的章节编号和标记应保留，不为套用默认目录而移动它们。

## Inputs and evidence handling

Extract these inputs before writing:

- **Error category:** for example kernel Oops/page fault, use-after-free, segfault, deadlock/D state, timeout, wrong result, or build failure.
- **Observed evidence:** raw logs, timestamps, process IDs, registers, call traces, test output, environment, and reproduction commands.
- **Proposed or confirmed change:** patch, code excerpt, commit, or a precise description; record who confirmed it and by what evidence.
- **Code context:** repository paths, functions, line numbers, and relevant pre/post code. Inspect the repository when paths are available.
- **Debugging access and artifacts:** reproducer, executable or module and its symbols, core/vmcore, trace buffers, logs, target host/VM, and tools actually available. Record revision and environment so commands can be replayed.
- **Verification boundary:** tests that were run, their exact outcome, and unrelated failures that must remain separate.

Label conclusions as one of:

- **事实 / evidence:** directly quoted or mechanically derived from the input.
- **推导 / inference:** a calculation or causal conclusion that follows from multiple facts; show the reasoning.
- **未知 / unknown:** information not supplied or not verified.

If a crucial input or executable debugging environment is missing, continue with an explicit limitation and a useful partial document. Give a concrete command plan, mark every unrun command as **待执行**, and do not claim the fix was independently derived or validated. A user's statement that a fix is confirmed may be reported as user-supplied evidence, never as a tool result.

## Tool-observed diagnosis: required

Select tools for the failure mechanism, not from a fixed checklist. Use more than one complementary observation method when it is needed to distinguish causes: for example GDB or crash for state and stacks, ftrace/trace-cmd or eBPF for temporal call paths, strace for syscalls, perf for timing, sanitizers or Valgrind for memory faults, and kernel logs/tracepoints for driver failures. Do not limit the investigation to GDB; use trace-based observation when ordering, concurrency, or intermittent behavior matters. The command patterns and selection guidance are in [references/methodology-and-template.md](references/methodology-and-template.md).

Before choosing a modification, state the competing hypotheses and the observation that would distinguish them. Run suitable commands against the available reproducer or supplied debug artifacts; record the exact command, target/context, relevant raw output, and what that output proves or rules out. Trace the first failure and the state transition that created it. Use the measurements to identify the violated invariant, then derive the modification that restores it. Re-run the same probes after the change when a testable build is available. Source reading explains observed behavior; it cannot substitute for missing runtime evidence.

For every tool actually used, teach the user its setup, commands in execution order, expected signal, observed result, interpretation, and any cleanup needed to leave tracing or breakpoints disabled. If a command needs adaptation, show the actual substituted paths, PIDs, symbols, events, and options used. Clearly separate executed commands and their real results from suggested commands. Do not list tools that did not contribute evidence as though they were used.

## Required reasoning workflow

Follow this order so a later symptom is not mistaken for the root failure:

1. **Normalize the incident.** Build a timeline from logs, process/thread IDs, test cases, and the first observable fault. Separate the first fault from later symptoms.
2. **Choose discriminating probes.** Name competing explanations and use debugger state, trace events, syscall traces, instrumentation, or sanitizer output to distinguish them. Record commands and raw results as the investigation proceeds.
3. **Locate the direct fault.** Map the instruction, fault address, error code, or wait site to source. Measure relevant pointer/index/size arithmetic or lock ownership with the available tools.
4. **Trace the shared state.** Observe the call chain and the object creation, mutation, publication, and use across time. Identify the invariant that the observed sequence violates.
5. **Prove the trigger sequence.** Show the smallest A → B → C reproduction with measured values and timestamps; investigate lifecycle and concurrency together, including stale readers, lock ordering, and cleanup paths.
6. **Derive and check the change.** Explain how the proposed change follows from observations and restores the invariant. Test competing explanations and re-observe the path after the change when possible; label any untested claim.
7. **Close with verification.** State exact commands, results, environment, and known unrelated failures. Distinguish a fixed reproducer from a green full suite.

Read [references/methodology-and-template.md](references/methodology-and-template.md) for evidence collection and causal reasoning, and [references/document-style.md](references/document-style.md) for the document structure and presentation. When only restyling an existing document, inspect its cited artifacts and preserve verification boundaries; do not rerun live debugging or tests merely to satisfy the section layout.

## Output contract

**硬性要求：使用本 skill 生成的文档必须是中文。** 无论输入日志、修改方法或参考模板使用哪种语言，文档标题、章节标题、正文分析、表格说明、图中的说明文字、修改理由、验证结论、白话版和领导版均须使用中文。参考文件中的英文模板仅表示结构，输出时必须转换为中文。

代码标识符、文件路径、命令、寄存器名和原始日志保持原文，不为满足中文要求而改写证据。专有名词首次出现时随文附中文解释，例如 OOB Write（越界写）；新增的教学注释使用中文。交付前检查整篇文档，确保没有残留的英文模板标题或英文说明段落。

The presentation contract and chapter contents are maintained in [references/document-style.md](references/document-style.md). Apply them to the evidence actually available: distinguish executed tool records from proposed commands, show before/after changes and their reasoning, and keep verification limits visible in both technical and plain-language explanations.

Use real repository code in examples when it is available. Mark omissions with `（此处需补充真实代码）` rather than fabricating code. Keep diagrams and prose consistent: diagrams must not introduce facts absent from the evidence.

When the user asks for a file, write the finished Markdown at the requested path; otherwise return the document in the response. Use a case-specific filename such as `<case>-error-analysis.md` only when no path is supplied. Generating the explanation does not authorize changing production/source files; make code edits only when the user separately requests an implementation.

## Specific patterns from the reference incident

When the inputs resemble a lazy auxiliary array attached to a resizable range, use these as hypotheses to test with the available debugger and trace evidence:

- Compare the size used when the array was allocated with the size used by the later bounds check.
- Convert a fault address into `base + index * element_size` and compare it with the allocation boundary.
- Treat “first operation Oopses while holding a mutex; later test hangs in mutex acquire” as a causal chain to prove, not as two independent test failures.
- A resize-time free alone is insufficient if a reader can retain the old pointer. Pair lifecycle invalidation with the existing mutator lock and reread start/size/pointer under that lock.
- Prefer a shared-path fix over skipping the visible test or fixing only one caller when the defect is in a common mapping/dispatch path.

