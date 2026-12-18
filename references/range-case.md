# 历史案例：可变地址范围与延迟分配的页位置数组

只在本案也涉及范围变更和辅助数组时参考。本页保留原分析对 galcore 故障的解释，未附原始工具会话。下面的函数、寄存器、数值和修复均属于历史案例，不能写成本次观测。

## 从容量变化追到故障地址

1. 首次注册创建 4 MiB 虚拟地址范围。`gckVM_UpdateLocation` 按 4 KiB 页延迟分配 `pageLocation`，共 `4 MiB / 4 KiB = 1024` 个 `int32` 元素，占 4096 字节。
2. 相邻注册进入 `_HostRegister` 的扩展分支。`gckVM_VARangeResize` 将 `range->size` 扩大到至少 8 MiB，旧数组仍只有 1024 项。
3. 下次 `gckVM_UpdateLocation` 用新范围检查 `pageOffset + pageCount`，允许偏移 `0x400`。原分析把写入位置定位为 `pageLocation[0x400]`。按调用方向读，相关路径为 `drv_ioctl → gckKERNEL_Dispatch → _HostRegister → gckVM_VARangeMap`。
4. 原分析中 `RDX` 是数组基址，`R13 = 0x400` 是页偏移，`CR2 = RDX + 0x1000`。下标 1024 对应 `1024 × 4 = 4096` 字节偏移，**恰好指向旧分配区间结束后的第一个字节**。判断写入方向还需要指令或访问记录。
5. 随后的 `cuMemAllocFromPoolAsync_ptsz` 阻塞在 `gckOS_AcquireMutex`。原分析将它归因于前一次 ioctl 持锁期间发生 Oops，正常解锁没有执行。新案件需核对锁身份、持有者、异常退出和等待关系，不能仅凭测试顺序归因。

## 检查修改能否同时保证容量和生命周期

历史修改在 `gckVM_VARangeResize` 更新范围时释放旧数组。`gckVM_UpdateLocation` 在同一把 `rangeLinkMutex` 内重新读取 `start/size/pageLocation`，完成检查、延迟分配和写入，所有出口配对解锁。旧缓存被清除后可由已有节点列表查找路径重建，代价是局部查找开销。

复用这套分析时逐项核实：

- 只释放旧数组时，读者能否在锁外保留并使用失效指针？
- 只加锁时，旧数组容量能否覆盖新范围？起点变化后，缓存下标的含义是否仍正确？
- 所有修改者和读者是否遵守同一同步约定？已有锁的保护范围、获取顺序和异常出口是否合适？
- 旧数据能否重建？若改为保留或搬迁数据，需要哪些地址重算、结构变化和额外成本？

用当前源码和观测决定方案，不能仅因现象相似就照搬释放或加锁策略。
