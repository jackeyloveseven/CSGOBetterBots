# Source 1（CS:GO Legacy）引擎逆向分析与原生深度优化蓝图

> **创建时间**：2026-12-23  
> **分析对象**：[`server.dll`](file:///d:/Program%20Files%20(x86)/Steam/steamapps/common/csgo%20legacy/csgo/bin/server.dll)（11.6 MB，PE `ImageBase = 0x10000000`）  
> **方法论**：二进制静态特征扫描 + 字符串交叉引用（Xref）+ 实测 `VPROF` 性能剖析 + 开源 `cstrike15_src` 结构对照

---

## 一、实测 VPROF 与逆向可行性基线

### 1.1 为什么 CS:GO Legacy 是绝佳的逆向标的
1. **二进制永久冻结**：官方不再更新 `server.dll` / `engine.dll` / `client.dll`，所有偏移和字节签名一次定位永久有效；
2. **完整调试/RTTI 线索**：实测扫描 `server.dll` 含有 **2 个 `CCSBot` MSVC RTTI（`.?AVCCSBot`）**、**19 个唯一 `CCSBot::*` VProf 字符串**、**18 个 `CNav*` 字符串**；
3. **VPROF 实测数据打破盲猜**（`de_dust2` 9-Bot 4,225 帧 / 23.47s 采样）：
   - 整个 128-tick 服务端仅占帧时间的 `17.86%`（0.99 ms/帧），全部 9 个 Bot AI（`CBotManager::StartFrame`）仅占 **`3.91%`（0.22 ms/帧）**；
   - **`CCSBot::ComputePath` 23.47 秒仅被调用 53 次**（合计 4.657 ms，**0.02% 帧时间**）——说明通过 Hook 寻路代价函数注入复杂变招**几乎零 CPU 开销**；
   - **真正的 Bot AI 耗时第一名**：`CCSBot::ComputePartPositions` → 服务端 `SetupBones`（`313.5 ms` / `1.34%`，占全部 Bot AI 耗时的 38%）。（已于 2026-12-23 在 `bot_stuff.sp` 通过 `GetCachedHeadPos` 1-Tick 坐标缓存初步治理。）

---

## 二、已核验 100% 唯一的 `server.dll` 符号与字节签名表

以下所有地址与字节序列均在当前磁盘上的 `csgo/bin/server.dll` 实测验证**唯一命中（`hits = 1`）**：

| 符号名 | 虚拟地址 (VA) | RVA (`server.dll + ...`) | 唯一字节签名 (`.text`) | 用途 |
|---|---|---|---|---|
| `TheNavMesh` (全局指针) | `0x10BA6798` | `+0xBA6798` | `8B 0D 98 67 BA 10`（186 处引用，位于 `ComputePath + 0x126` / `CheckAreaAgainstAllZoneAreas + 0x112`） | 全局 `CNavMesh*` 单例，直接访问全地图 `.nav` 拓扑 |
| `TheBots` (全局指针) | `0x10BA5C98` | `+0xBA5C98` | `8B 15 98 5C BA 10` | 全局 `CCSBotManager*` 单例 |
| `CCSBot::ComputePath` | `0x104F5A10` | `+0x4F5A10` | `55 8B EC 81 EC B8 00 00 00 53 56 57 8B F9 F3 0F 11 5D E4` | Bot 计算 A* 路径主入口 |
| `NavAreaBuildPath<BotPathCost>` | `0x104E1830` | `+0x4E1830` | `55 8B EC 83 E4 F8 83 EC 48 56 57 8B F9 89 54 24 14 8B` | `ComputePath + 0x2E3` 调用的核心 A* 构路模板实例 |
| `NavAreaBuildPath<ShortestPathCost>` | `0x104EE730` | `+0x4EE730` | `55 8B EC 83 E4 F8 83 EC 50 56 8B F1 89 54 24 14 8B 0D` | 最短路径 A* 实例 |
| `CNavMesh::GetNavArea` | `0x1061A970` | `+0x61A970` | `55 8B EC 83 E4 F8 81 EC 90 00 00 00 56 8B F1 F3 0F 11 54 24` | 坐标 → `CNavArea*`（28 处调用） |
| `CNavMesh::GetNearestNavArea` | `0x1061B030` | `+0x61B030` | `55 8B EC 83 E4 F8 81 EC 00 01 00 00 8B C1 0F 28 C3` | 坐标 → 最近 `CNavArea*`（55 处调用） |
| `CCSBot::UpdatePathMovement` | `0x104F48A0` | `+0x4F48A0` | `55 8B EC 83 E4 F0 83 EC 68 56 57 8B F9 F3 0F 11 5C 24 28` | 路径跟进与转向 |
| `CCSBot::UpdateLookAround` | `0x104FD1A0` | `+0x4FD1A0` | `55 8B EC 83 E4 F0 81 EC 58 01 00 00 56 57 8B F9` | 视野搜点 |
| `CCSBot::FindMostDangerousThreat` | `0x104FE130` | `+0x4FE130` | `55 8B EC 81 EC EC 00 00 00 53 8B D9 8B 0D 4C A3 7E 10 56 57` | 目标威胁排序 |
| `CCSBot::IsVisible(player)` | `0x104FC610` | `+0x4FC610` | `55 8B EC 83 E4 F8 83 EC 1C 53 8B D9 8B 0D 4C A3 7E 10 56 57` | 玩家可见性判定 |

---

## 三、两大可落地原生工程架构

### 架构 1：零拷贝 `TheNavMesh` + `BotPathCost` 动态路线权重（核心突破）
- **痛点**：`bot_tactics.cfg` 只能靠静态坐标；而原版 `navmesh.sp` 把 `.nav` 复制成上万个 SourcePawn `ArrayList`，吃内存又卡顿。
- **原生方案**：编写极轻量的 C++ SourceMod Extension（或 `sourcescramble` / DHook）：
  1. 通过 `TheNavMesh` (`+0xBA6798`) 直接读取服务端内存里已经加载好的 `CNavArea` 链表（**0 字节额外内存开销，自动适配所有官方图与创意工坊图**）；
  2. Hook `NavAreaBuildPath<BotPathCost>` (`+0x4E1830`)，在 A* 扩展邻居 `CNavArea` 时按回合剧本/烟雾/火区/队友阵亡地点动态调整 `cost` 倍率：
     - 例如「绕后 / Lurk」角色自动把敌方高交火区域或中路 `CNavArea` 的代价乘以 `5.0`，原生 A* 会**自己规划出完全不撞墙的真实绕后路径**；
     - 发现某通道被烟雾封锁且当前剧本为 Default/Fake 时自动绕行。

### 架构 2：推送上游 `manicogaming/CSGOBetterBots` 的 3 阶段 PR 拆分规范
1. **PR #1（纯性能与 Bug 修复，最易合入）**：
   - `SimulateGrenade` / `SolveGrenadeToss` 算力降维 + 每 tick 全服算雷预算；
   - `GetCachedBone` + `GetCachedHeadPos`（1-Tick 骨骼坐标缓存）；
   - 修复捏雷 128Hz 重复下发、`IsSafe` 切刀打断下包、`Timer_EnableSwitch` 时间窗改造、剥离 `navmesh.sp` 改用 `TR_TraceRayFilter` + `SmartBotMoveTo` 防抖、SM 1.13 编译兼容。
2. **PR #2（可配置战术导演增强）**：
   - 剥离中文硬编码，接入 `translations/`，提供 `bs_tactics` 开关、T/CT 多剧本、C4 不分配给诱饵/老六、CT 绕后回防、多样化交火身法与受伤换位。
3. **PR #3（C++ `TheNavMesh` / `BotPathCost` 扩展）**：
   - 提供 Windows/Linux 签名与源码，彻底解锁原生 A* 动态变招寻路。

---

## 四、已踩坑禁区（实测验证）
- **严禁局内调用 `flush`**：2026-12-23 实测 `flush; mem_compact` 虽能短暂释放 `ColorMesh`/`AnimBlock`，但在 `mat_queue_mode 2` + `cl_threaded_bone_setup 1` 下会抽走工作线程正在读的指针，**下一帧直接触发退出/崩溃**。
- **严禁调用 `SDKUnhook`**：SourceHook 移除条目不同步 `m_State`，回调栈内解钩必引发 UAF 崩溃。
