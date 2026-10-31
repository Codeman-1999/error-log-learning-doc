# Evidence-backed error learning document method

This reference captures the reusable reasoning style behind the `test_driver_api[cuMemAllocFromPoolAsync_ptsz]` analysis. It is a method, not a claim that every future incident has the same functions, sizes, or root cause.

## Debug with tools before naming the fix

Treat a supplied fix as a candidate. Write down at least two plausible causes and what observation would distinguish them. Choose tools according to the missing evidence. Logs and source identify where to probe; measurements establish what actually happened. When a runnable target is available, collect observations before modifying code and repeat the decisive probes afterward. If only saved logs, traces, or a core/vmcore are available, analyze those with the relevant tools and state which live observations remain missing. Do not say the fix was tool-derived when no such evidence exists.

| Question | Useful tools | Evidence to capture |
| --- | --- | --- |
| Which instruction and state failed? | GDB, crash, KGDB, LLDB | stack, registers, locals, disassembly, memory, matching source revision |
| Which call ran first and changed shared state? | ftrace, trace-cmd, eBPF/bpftrace, application tracepoints | timestamped entry/exit and state values across threads |
| Which syscall or file operation failed? | strace, logs | syscall arguments, return code, process identity, timing |
| Where is time spent or which thread is stuck? | perf, scheduler tracepoints, GDB thread stacks | samples or wait events and their stacks |
| Is memory corrupted, leaked, or used after free? | ASan/KASAN, UBSan, kmemleak, Valgrind | allocation/free/access stack and address or leak record |

Do not run every tool by default. Use another method when the first cannot distinguish the competing causes. Kernel tracing and live debugger attachment can alter timing; record that limitation, keep probes narrow, and restore tracing state after capture. Commands below are **templates**, not claims that a tool was run. Replace placeholders with real values, verify the target's tool syntax and permissions, and record the actual command and output in the finished document.

### Command patterns to adapt and report

1. **Debugger or saved core:** confirm binary/module symbols match the failing build. For user space, inspect a saved fault with `gdb -q <binary> <core>` or reproduce live with `gdb -q --args <binary> <arguments>` and `run`; then capture `bt full`, `frame 0`, `info registers`, `info locals`, `x/i $pc`, and `list`. For a kernel vmcore, use `crash <vmlinux> <vmcore>` and capture `bt`, `log`, `ps`, and the relevant task/structure inspection. Report the values used in address or lock calculations.
2. **Kernel function trace:** on an isolated/reproducible target, identify tracefs (`/sys/kernel/tracing` or `/sys/kernel/debug/tracing`), record existing state with `sudo cat <tracefs>/current_tracer` and `sudo cat <tracefs>/set_graph_function`, then run `echo 0 | sudo tee <tracefs>/tracing_on`, `echo | sudo tee <tracefs>/trace`, `echo function_graph | sudo tee <tracefs>/current_tracer`, `echo <function> | sudo tee <tracefs>/set_graph_function`, `echo 1 | sudo tee <tracefs>/tracing_on`, `<reproducer-command>`, `echo 0 | sudo tee <tracefs>/tracing_on`, and `sudo cat <tracefs>/trace`. Restore the saved tracer and filter after collection. `trace-cmd record -p function_graph <reproducer-command>` followed by `trace-cmd report` is an alternative where installed. Capture both the mutator and failing reader when ordering matters.
3. **Dynamic tracepoints:** use `bpftrace -l '<probe-pattern>'` to confirm a probe exists, then run a narrowly filtered `bpftrace -e '<probe-program>'` while reproducing. Print process/thread identity, timestamp, and the specific state fields needed to distinguish the hypotheses. Include the exact program, filter, command, and resulting lines; stop the probe after collection. Do not invent argument offsets or structure layouts.
4. **System calls and timing:** run `strace -ff -ttT -o <trace-prefix> <reproducer-command>` for per-process syscall traces, or `perf record -g -- <reproducer-command>` and `perf report` for sampled stacks. Record the relevant lines or samples, their timestamps/return codes, and why they narrow the cause.
5. **Memory instrumentation:** if the build supports it, enable the appropriate sanitizer or leak detector, reproduce with the same inputs, and preserve the report with allocation/free/access stacks. State the build flags or runtime settings actually used. A sanitizer finding is evidence for the reported access, not automatic proof that a proposed patch is complete.

For each actual tool, the document must give: setup and environment; the question being tested; exact commands in run order; relevant raw output; interpretation and rejected hypothesis; cleanup or reset; and the post-change command/result when run. Put unrun commands in a separate **待执行** plan. Never present an expected output as observed output.

## 1. Normalize the incident before explaining it

Create an evidence table first:

| Time | Process/thread or test | Direct observation | Role |
| --- | --- | --- | --- |
| first fault | PID/comm/test if available | Oops, exception, wrong result, or first timeout | candidate root event |
| later symptom | another PID/test if available | lock wait, D state, no output, retry failure | possible consequence |
| verification | test command/environment | pass, fail, counter, or missing evidence | scope of conclusion |

Do not use the test name printed immediately before a hang as proof that that test caused the corruption. Use process identity and timestamps to determine which event happened first. Explicitly say when a process name is an API alias, truncated `comm`, or a different runtime/driver naming layer.

## 2. Turn raw crash data into a mechanical proof

For an Oops/page fault or memory exception, capture:

- instruction pointer and symbol offset;
- fault address (`CR2`, exception address, or equivalent);
- base pointer and index registers from the disassembly/source;
- access direction and size;
- call trace;
- allocation size and element size from source.

Then show the arithmetic in the document. A generic example is:

```text
array_capacity = allocation_bytes / element_size
fault_offset   = fault_address - array_base
fault_index    = fault_offset / element_size
```

If `fault_index == array_capacity`, the first write is exactly one element beyond the allocation. If the fault address is one page after a page-sized allocation, show both the byte and page calculations. Do not claim the calculation proves the mutating caller until the call chain and state owner are also traced.

For a user-space segfault, use the same structure with the signal, instruction, mapped region, and allocator metadata. For a timeout/deadlock, replace address arithmetic with a wait-for graph: waiter → lock/resource → owner/path that failed to release.

## 3. Trace the common path and name the invariant

Present the call chain in execution order, for example:

```text
public API/test
  → ioctl/dispatcher or runtime boundary
  → registration/map/resize operation
  → shared-state update
  → failing read/write or wait
```

At each hop state the function's role and the evidence that places it in the path. Then write one invariant in plain language. Typical examples:

- `metadata capacity == owner range size / page size`;
- a pointer is not used after the object is invalidated;
- bounds check and write use the same state snapshot;
- every lock acquisition has a matching release on success, error, and early return;
- a published object is fully initialized before another thread can observe it.

The root-cause paragraph should name the invariant violation, the mutator that created it, and the access that exposed it.

## 4. Prove the smallest trigger sequence

Use an A/B/C sequence rather than a chronological dump:

- **A — initial state:** object/range is created; lazy metadata is allocated using size `S`.
- **B — mutation:** a second operation expands, moves, frees, or republishes the object; identify the exact branch and whether metadata follows.
- **C — exposure:** a later map/update/read uses the new state with stale metadata, or races with the mutation; show the resulting index, address, wait, or wrong value.

If the fix changes this order, add a second “after fix” sequence showing the new synchronization and allocation behavior. Keep line references tied to the current source revision supplied by the user; do not silently reuse stale line numbers.

## 5. Treat lifetime and synchronization as one proof

For a resizable object with a lazy auxiliary array, the safe pattern is:

1. Mutator takes the existing object/range lock.
2. Mutator changes the owner size/start and invalidates or replaces the auxiliary array.
3. Reader takes the same lock before reading the owner and auxiliary pointer.
4. Reader rereads all related fields under the lock.
5. Reader performs bounds check, lazy allocation, and use while the lock is held.
6. Every return path releases the lock exactly once.

Explain why the free and the lock are both needed. Freeing only restores capacity on the next lazy allocation but can leave a reader with a stale pointer. Locking only serializes access but can still leave a permanently undersized array. If a different lock is proposed, compare lock ownership and ordering with all callers; reuse an existing lock only when it protects the same state and does not introduce a cycle.

## 6. Explain the patch by invariant, not by line count

For each changed block, use this mini-format:

```text
Change:     what was added/removed
Location:   file/function/line or supplied diff hunk
Invariant:  what must now be true
Failure:    which observed evidence it prevents
Scope:      which shared callers benefit
Cost:       performance, cache loss, allocation, ABI, or review risk
```

If the chosen fix clears cached metadata and relies on an existing slower lookup path, say so. If preserving cache contents would require a structure/ABI change or address rebasing, state why that was rejected. Do not describe an alternative as unsafe unless the supplied code and concurrency model support that conclusion.

## 7. Build diagrams that carry evidence

Use the smallest useful diagrams:

- **Flowchart:** first fault → resource left inconsistent → later symptom.
- **Sequence diagram:** competing reader/mutator operations and lock ownership.
- **Memory geometry:** allocation boundary, current logical size, first invalid index, and fault address.
- **Timeline:** separate processes, timestamps, and causal arrow.

Diagrams should label functions with their role and scenario, not merely repeat names. For example, “resize: expands shared range” is more useful than only `VARangeResize`. Keep every numeric label consistent with the arithmetic in prose.

## 8. Verification and limits

Report the exact environment when supplied: kernel/driver build, hardware or VM, revision, test command, repetition count, and log query. Useful evidence includes:

- original reproducer no longer faults;
- related callers on the same common path;
- BUG/Oops/ASAN/UBSAN counters before and after;
- no new lock wait, UAF, or leak signal;
- a separate record for unrelated failures (for example a user-space segfault in a different feature family).

Use wording proportional to evidence: “22/22 passed in the supplied QEMU run” is valid; “all cases are fixed” is not unless the full suite was actually run. If no verification was supplied, give a concrete command plan and mark the result as unverified.

## 9. 文档结构与排版

新建完整文档使用 [document-style.md](document-style.md) 中的默认 0—9 节结构。该文件统一维护开头速览、工具记录格式、图表配色和布局、修改前后代码、白话／LD 版及全景图，避免出现多个互相冲突的模板。

本参考保留证据分析方法，不另定义章节顺序。按问题规模调整详细程度；缺少证据时保留明确的“未知／待执行”说明，不为填满章节虚构工具结果或图中数值。原始日志只摘录足以支撑分析的片段，完整记录通过链接提供。

## 10. Anchor case: the resizable range and lazy page-location array

The source document demonstrates the method with a galcore driver fault. Keep these facts as a pattern for reasoning, not as defaults for unrelated incidents:

This historical example has no tool command transcript in this reference. Do not describe any of its conclusions as newly observed through GDB or tracing unless the raw artifact is actually available and inspected.

1. The first registration creates a 4 MB virtual-address range. `gckVM_UpdateLocation` lazily allocates `4 MB / 4 KB = 1024` `int32` entries, or one 4 KB page.
2. A neighboring registration enters `_HostRegister`'s range-extension branch. `gckVM_VARangeResize` changes `range->size` to at least 8 MB but, before the fix, leaves the 1024-entry `pageLocation` array in place.
3. The next `gckVM_UpdateLocation` checks `pageOffset + pageCount` against the new range size, so offset `0x400` is accepted. The first write targets `pageLocation[0x400]`.
4. The log arithmetic closes the proof: `RDX` is the array base, `R13 = 0x400` is the page offset, and `CR2 = RDX + 0x1000`; the write is exactly one 4 KB page beyond the old allocation. The call trace places the operation under `gckVM_VARangeMap → _HostRegister → gckKERNEL_Dispatch → drv_ioctl`.
5. A later `cuMemAllocFromPoolAsync_ptsz` test is blocked in `gckOS_AcquireMutex` because the earlier Oops happened on a locked ioctl path and normal unlock did not run. The later test is a victim symptom, not proof that it performed the bad write.
6. The accepted fix has two inseparable parts: `gckVM_VARangeResize` frees the old `pageLocation` after changing the size, and `gckVM_UpdateLocation` takes the same `rangeLinkMutex`, rereads `start/size/pageLocation` under the lock, performs the check/allocation/write in that critical section, and releases the lock on every exit.
7. Clearing the cache is an intentional trade-off: the existing node-list lookup can rebuild correct information, so a cross-structure “preserve and move entries” change is unnecessary. The document must state that this is a local performance cost, not a functional guarantee beyond the supplied verification.

For a different incident, substitute its own object, arithmetic, lock, and validation. Never copy these function names or numbers merely because the error category sounds similar.

