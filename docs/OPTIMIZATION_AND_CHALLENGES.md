# CS:GO Legacy 本地 9-Bot 服务器：性能优化、AI 战术变招与架构挑战文档

> **文档创建时间**：2026-12-23  
> **适用环境**：CS:GO Legacy（32 位 Windows Listen Server）+ SourceMod `1.13.0.7297`  
> **前置交接文档**：[`PROJECT_HANDOFF_DOC.md`](file:///d:/Program%20Files%20(x86)/Steam/steamapps/common/csgo%20legacy/csgo/addons/sourcemod/PROJECT_HANDOFF_DOC.md)

---

## 一、实证诊断基线（崩溃转储与系统瓶颈）

通过对 `D:\items\code\csgo-crash\dumps\` 及游戏根目录 `.mdmp` 崩溃转储文件、`addons/sourcemod/data/mem_stat.txt` 与 `addons/sourcemod/logs/errors_20261223.log` 的二进制与日志分析，确认当前“CPU 占用高 + 极易闪退”并非单一插件 Bug，而是 **32 位 4GB 虚拟地址空间（VA）耗尽/碎片化** 与 **128-tick Listen Server 主线程热点** 叠加所致：

### 1.1 真实崩溃转储铁证
| 转储文件 | 异常码与位置 | 关键现场 | 根因定性 |
|---|---|---|---|
| `csgo.exe.22700.dmp` (2026-12-23 13:59) | `0xc0000409` at `tier0.dll+0x29314` | `VM Commit ~4019 MB`, `attempted allocation size: 22369828` (22.37 MB) | **32 位 4GB VA 耗尽 (OOM)** |
| `csgo.exe.17732.dmp` (2026-12-23 14:25) | `0xc0000409` at `tier0.dll+0x29314` | `VM Commit ~4003 MB`, `attempted allocation size: 5592432` (5.59 MB), `p250_casette.vtf` | **32 位 VA 耗尽 + 武器 `.vtf` 贴图加载触发** |
| `csgo_20261223_135904_1_x1869EEF8.mdmp` | `0x80000003` at `KERNELBASE.dll+0x16d6b4` | `VM Commit ~4019 MB`（紧随 `22700` OOM 后引擎断点） | **OOM 连锁中断** |
| `csgo.exe.21884.dmp` / `5620.dmp` / `9812.dmp` | `0xc0000005` at `tier0.dll+0x1d889` | 无 OOM 字符串，多在关闭进程时出现 | 退出阶段已知清理异常（非局内主因） |

> 注：`mem_stat.txt` 在连续运行 65 分钟后记录到：`VA = 2566 MB`、`私有内存 = 1687 MB`、**`最大连续空闲块 = 264 MB`（warn）**。32 位进程一旦经过换图（`changelevel`）产生堆碎片，即使总空闲 VA 还有数百 MB，只要连续空闲块跌破 5–22 MB，加载一张高清 `.vtf` 贴图或 `filesystem_stdio` 缓冲就会直接在 `tier0.dll+0x29314` 触发 OOM 闪退。

### 1.3 2026-12-23 实测对比：纹理流送 + 中档贴图 + GeoIP 清理
在保留全部 46 个插件（含 `weapons.smx` / `gloves.smx` / `csgo_weaponstickers.smx` / `musickit.smx`）的前提下，实测开启「纹理流送 = 已启用」+「模型/贴图细节 = 中」前后对比（同为 `de_dust2` 9-Bot 实战）：

| 实测指标 | 优化前（`mat_picmip -1`, 流送关闭） | 优化后（流送开启 + 中档贴图） | 改善幅度 |
|---|---:|---:|---|
| **32 位已用 VA** | `3701.4 MB` | **`3129.4 MB`** | **-572.0 MB** |
| **32 位总空闲 VA** | `390.2 MB` | **`966.6 MB`** | **+576.4 MB (+148%)** |
| **最大连续空闲块** | `221.1 MB` | **`912.2 MB`** | **4.1 倍暴涨** |
| **CPU 活跃核心** | `1.80 核 (5.6%)` | **`1.12 核 (3.5%)`** | **-38%** |

此外：
- `de_inferno` 换图后连续运行 12.9 分钟实时监测：`FreeVA = 729.5 MB`、`LargestFree = 304.1 MB`、`CPU = 2.69 核 (8.4%)`，[`errors_20261223.log`](file:///d:/Program%20Files%20(x86)/Steam/steamapps/common/csgo%20legacy/csgo/addons/sourcemod/logs/errors_20261223.log) 0 新增报错；
- 实测发现本地 `GeoLite2-City.mmdb`（`59.8 MB`）无任何插件引用且精准卡在 `0x7fff0000`（2GB 边界），已重命名为 `GeoLite2-City.mmdb.disabled`，下次开图再省 `59.8 MB` 连续空间；
- 实测验证 `flush` 命令在多线程渲染下会抽走工作线程在用指针引发闪退，**严禁在局内使用 `flush`**；
- 新增 [`bot_stuff.sp`](file:///d:/Program%20Files%20(x86)/Steam/steamapps/common/csgo%20legacy/csgo/addons/sourcemod/scripting/bot_stuff.sp) 的 `GetCachedHeadPos`（1-Tick 头部骨骼坐标缓存）直击 `VPROF` 实测占 Bot AI 耗时 38% 的服务端 `SetupBones` 热点；
- 修复 [`csgo_weaponstickers.sp`](file:///d:/Program%20Files%20(x86)/Steam/steamapps/common/csgo%20legacy/csgo/addons/sourcemod/scripting/csgo_weaponstickers.sp) 与 [`database.inc`](file:///d:/Program%20Files%20(x86)/Steam/steamapps/common/csgo%20legacy/csgo/addons/sourcemod/scripting/quasemago/csgo_weaponstickers/database.inc)：改用显式列名查询、自动探测 `team` 列兼容 2025 魔改表结构、修复本地服异步竞态与 SQLite 占位符错位，并新增 `sm_stickers_diag` 诊断命令；
- Source 1 二进制逆向蓝图与唯一签名表详见：👉 [`SOURCE1_RE_BLUEPRINT.md`](file:///d:/Program%20Files%20(x86)/Steam/steamapps/common/csgo%20legacy/csgo/addons/sourcemod/SOURCE1_RE_BLUEPRINT.md)。

### 1.2 五大 CPU 与内存隐形杀手
1. **静默开启的 128Hz GOTV**：`cfg/sourcemod/sourcemod.cfg` 末尾执行了 `exec gotv.cfg`，开启了 `tv_enable 1`、`tv_delay 10`、`tv_transmitall 1`。本地单人 9-Bot 对局并不需要 GOTV，它会在 128-tick 下额外做全实体快照打包与 10 秒内存环形缓冲，成倍放大 CPU 与 VA 碎片。
2. **47 个探员模型全量强制预加载 + 双重冲突**：`agent_randomizer.sp` 每图对 47 个探员调用 `PrecacheModel(..., true)`（强制常驻），同时 `bot_inventory.sp` 的 `sm_botinv_agent_chance` 仍为 `35.0`，两者叠加每局吃掉大量模型/贴图地址空间。
3. **~315 把武器独立随机皮肤导致 `.vtf` 爆炸**：`bot_inventory.sp` 为 9 个 Bot × ~35 种武器各自随机皮肤，每款皮肤约 5.6–22.4 MB `.vtf`（正是 `17732.dmp` 崩溃前正在加载的资源），且 `OnClientPostAdminCheck` 对每位 Bot 执行全量 Crate 嵌套遍历（9 Bot 进服约 63 万次跨插件 native 调用）并在发枪/手套时对 FakeClient 调用 `ForceUpdate`。
4. **`bot_stuff.sp` 高频热路径残余开销**：
   - `CCSBot_GetPartPosition`（128Hz 瞄准高频调用）未先判断 `iPart != 2` 就做未缓存的 `LookupBone(iPlayer, "head_0")`；
   - `CCSBot_SetLookAt` 每次听到声音/打碎玻璃都 `CreateTimer(5.0, Timer_EnableSwitch, ...)`（无 `TIMER_FLAG_NO_MAPCHANGE` 且无去重）；
   - `DelayThrow` 的 `Timer_DontForceThrow` 无句柄回收且缺 `TIMER_FLAG_NO_MAPCHANGE`；
   - `ProcessGrenadeThrow` 算雷后，下一帧 `OnPlayerRunCmd` 因 `g_bNadeResolved == false` 又重算一次 `SolveGrenadeToss`；
   - 回合结束全灭后 128Hz 重复执行 `ResetNadeTimestamps()` 与重复 `SwitchWeapon(..., KNIFE)`；
   - 头不可见时 `SelectBestTargetPos` 最多遍历 20 块细碎骨骼（含手腕、脚踝）做射线检测；
   - `OnPluginStart` 缺少 Late-Load 自愈。
5. **46 个插件 + MySQL 重连失败噪音**：`plugins/` 下同时运行 46 个插件，其中 `sqlmatch.smx`、`kento_rankme.smx`、`weapons.smx`、`gloves.smx`、`csgo_weaponstickers.smx`、`clientprefs.smx` 在未启动本地 MySQL 时反复报错并重试连接。

---

## 二、本次已落地优化清单（2026-12-23）与一键回退

### 2.1 CPU 与 32 位 VA 减负改动
| 文件 | 核心改动 | 预期收益 |
|---|---|---|
| [`sourcemod.cfg`](file:///d:/Program%20Files%20(x86)/Steam/steamapps/common/csgo%20legacy/csgo/cfg/sourcemod/sourcemod.cfg) | 注释 `exec gotv.cfg`，显式设 `tv_enable 0`，清理 `mp friendfire 1` 错拼与重复 `sv_lan 1` | 消除 128Hz GOTV 全实体打包 CPU 与 10s 缓冲内存 |
| [`agent_randomizer.sp`](file:///d:/Program%20Files%20(x86)/Steam/steamapps/common/csgo%20legacy/csgo/addons/sourcemod/scripting/agent_randomizer.sp) | 新增 `sm_agent_pool_per_team`（默认 `4`）与 `sm_agent_keep_per_map`（默认 `1`），`PrecacheModel` 改 `preload=false` | 每图从 47 个常驻探员降到 8 个按需加载，省约 300–500 MB 32 位 VA |
| [`bot_inventory.sp`](file:///d:/Program%20Files%20(x86)/Steam/steamapps/common/csgo%20legacy/csgo/addons/sourcemod/scripting/bot_inventory.sp) | 预构建 `StringMap` 查表替代进服 ~63 万次 Crate 嵌套循环；新增每图共享皮肤池 `sm_botinv_skin_pool_size`（默认 `2`）；跳过 FakeClient `ForceUpdate` | 消除进服卡顿；武器 `.vtf` 贴图 VA 占用大幅下降 |
| [`bot_inventory.cfg`](file:///d:/Program%20Files%20(x86)/Steam/steamapps/common/csgo%20legacy/csgo/cfg/sourcemod/bot_inventory.cfg) | `sm_botinv_agent_chance "0.0"`、`sm_botinv_skin_pool_size "2"` | 彻底消除与 `agent_randomizer` 的探员模型双重加载 |
| [`bot_stuff.sp`](file:///d:/Program%20Files%20(x86)/Steam/steamapps/common/csgo%20legacy/csgo/addons/sourcemod/scripting/bot_stuff.sp) | 9 处热路径修复：骨骼缓存接入 `GetPartPosition`、时间窗替代 `Timer_EnableSwitch`、修复 `DelayThrow` 句柄与跨图标志、算雷位移>24码才重算、回合末 `ResetNadeTimestamps` 去重、切刀先判当前槽位、骨骼扫描从 20 块精简为 8 块、蹲射前判 `!bIsDucking` 短路射线、补齐 Late-Load 自愈 | 显著降低 128-tick `OnPlayerRunCmd` 与 `SetLookAt` / `GetPartPosition` 的 CPU 尖峰，消除跨图定时器隐患 |

### 2.2 一键回退指南
所有历史备份已统一归档至 `addons\sourcemod\_backups_archive\`（`.bak_orig` 原地保留以保证 `一键还原NavMesh和原版Bot.bat` 正常运行）。如需回退 2026-12-23 的改动，在 PowerShell 中执行对应恢复命令并在游戏控制台 `sm plugins reload <plugin>` 即可：
```powershell
# 示例：回退 2026-12-23 改动前的插件与配置
Copy-Item "addons\sourcemod\_backups_archive\plugins\bot_stuff.smx.bak_20261223" "addons\sourcemod\plugins\bot_stuff.smx" -Force
Copy-Item "addons\sourcemod\_backups_archive\plugins\agent_randomizer.smx.bak_20261223" "addons\sourcemod\plugins\agent_randomizer.smx" -Force
Copy-Item "addons\sourcemod\_backups_archive\plugins\bot_inventory.smx.bak_20261223" "addons\sourcemod\plugins\bot_inventory.smx" -Force
Copy-Item "addons\sourcemod\_backups_archive\plugins\csgo_weaponstickers.smx.bak_20261223" "addons\sourcemod\plugins\csgo_weaponstickers.smx" -Force
Copy-Item "addons\sourcemod\_backups_archive\cfg\sourcemod.cfg.bak_20261223" "cfg\sourcemod\sourcemod.cfg" -Force
Copy-Item "addons\sourcemod\_backups_archive\cfg\bot_inventory.cfg.bak_20261223" "cfg\sourcemod\bot_inventory.cfg" -Force
Copy-Item "addons\sourcemod\_backups_archive\cfg\agent_randomizer.cfg.bak_20261223" "cfg\sourcemod\agent_randomizer.cfg" -Force
```
> 若只想保留 CPU/VA 修复而临时关闭战术导演与身法变招，无需回退文件，直接在游戏控制台输入 `bs_tactics 0` 即可即时退回原版随机行为。

---

## 三、AI Bot 战术变招系统设计说明

为解决“Bot 行动路径死板、每局走法雷同、CT 士气锁死 `-3` 不敢前压、交火固定蹲射木桩”的问题，本次在 [`bot_stuff.sp`](file:///d:/Program%20Files%20(x86)/Steam/steamapps/common/csgo%20legacy/csgo/addons/sourcemod/scripting/bot_stuff.sp) 中新增了低频（1.5s 周期）**回合战术导演（Round Tactical Director）**，配合外部坐标配置 [`bot_tactics.cfg`](file:///d:/Program%20Files%20(x86)/Steam/steamapps/common/csgo%20legacy/csgo/addons/sourcemod/configs/bot_tactics.cfg)（涵盖 10 张官方地图共 90 个来自 `bot_nades.txt` 实测站位的可达地面锚点，零 NavMesh 依赖）：

### 3.1 剧本矩阵与变招机制
- **T 方 10 套剧本（5 大类 × A/B 双方向，连局去重 + 经济加权）**：
  - `Rush A / Rush B`：全员 `FASTEST_ROUTE` + 高士气提速冲击（手枪局/Eco 局权重提升）；
  - `Default A / Default B`：前期分路控图（A/中路/B），16–24s 后或**拿到 CT 首杀（`OnPlayerDeath`）后立刻提速集结**；
  - `Split A / Split B`：2 人主路 + 其余走中路/夹击点，12–18s 后双线同步进点；
  - `Fake A→B / Fake B→A`：2 名非带包队友去假点制造动静，**带包者与主力在另一侧静步等待**，14–20s 后同步真打；
  - `Lurk A / Lurk B`：4 人主攻，1 名非带包 Bot 作为 `ROLE_LURKER` 静步单摸另一侧防前压/断回防。
- **CT 方 7 套剧本（连局去重 + 解除 `-3` 士气硬锁）**：
  - `Standard (2-1-2)`、`Push A / Push Mid / Push B`（开局前压抢信息，11–16s 后按 `SAFEST_ROUTE` 回撤包点）、`Stack A / Stack B`（4-1 重兵赌点，Eco 局高频触发）、`Mid Contest`（双人中路协同）；
  - **下包后分路绕后回防**：存活 CT ≥ 2 时，自动挑选距 C4 最远的 1 名空闲 CT 经 `ct_flank` 用 `SAFEST_ROUTE` 迂回夹击，其余 CT 正面施压。
- **微观对枪与行动变招**：
  - **3 种交火身法风格**（每回合每 Bot 随机分配）：蹲射泼水（45%）、站姿急停点射（30%，屏蔽自动 `IN_DUCK`）、横移拉枪（25%，接敌前 `0.18–0.28s` 横移拉出掩体再急停开火）；
  - **受伤概率缩回换位**（`OnPlayerHurt`）：血量 `1–65` 且非 Rush/下包/拆包状态时，35% 概率调用 `BotTryToRetreat` 缩回掩体；
  - **定点道具概率化**：`bs_nade_lineup_chance`（默认 `65.0`），避免每局 100% 在固定点位打卡丢同一颗烟。

### 3.2 新增 ConVar 与调试指令
- `bs_tactics`（默认 `1`）：战术导演与身法变招总开关；
- `bs_tactics_announce`（默认 `1`）：回合开始向真人玩家所在阵营播报己方剧本（不剧透敌方）；
- `bs_nade_lineup_chance`（默认 `65.0`）：路过 `bot_nades.txt` 点位时的投掷概率；
- `sm_tactics_status`：查看己方当前剧本（加参数 `all` 可查看双方调试状态）；
- `sm_agent_pool_per_team`（默认 `4`）、`sm_agent_keep_per_map`（默认 `1`）；
- `sm_botinv_skin_pool_size`（默认 `2`）。

> **控制权优先级**：一旦玩家使用 `sm_mark`（鼠标中键）接管队友、Bot 正在播放 `botmimic` 定点道具、正在交火、或处于下包/拆包/躲雷/躲火状态，战术导演**绝对让权**；若连续 4.5s 朝战术锚点移动距离未缩短 48 码，自动释放给原生 `CCSBot`。

---

## 四、面临的 5 大核心结构性挑战（为什么单靠脚本有天花板）

1. **32 位 Listen Server 的 4GB VA 硬上限与换图堆碎片（无解的进程架构瓶颈）**
   - `csgo.exe` 是 32 位 LAA 程序，客户端渲染（`nvd3dum.dll`、`nvgpucomp32.dll`、`client.dll`、Panorama `v8.dll`）与服务端（`server.dll`、SourceMod、46 个插件）挤在同一个 4GB 虚拟地址空间里。227 个已加载 DLL 光镜像本身就占了 **525.6 MB**。
   - 即使压低了探员与皮肤贴图，只要连续打完一局触发 `changelevel` 换图，32 位堆碎片仍会导致连续空闲块从数百 MB 跌落，最终在加载大贴图时触发 `tier0.dll+0x29314` OOM。
2. **Valve 原版 `CCSBot` C++ 状态机的黑盒抢控**
   - `CCSBot::Update` 在 C++ 层每帧都在运行自己的寻路、掩体、持枪与任务状态机。SourcePawn 只能在外部通过 `MoveTo`、`SetLookAt`、`OnPlayerRunCmd` 做周期性干预。
   - 干预太频繁会导致 Bot 原地抽搐、丢包或卡墙；干预太稀疏则会迅速被 C++ 原生逻辑覆盖回默认路径。
3. **剥离 `navmesh.sp` 后的空间拓扑盲区**
   - 为根治 4,200 行 `navmesh.sp` 的内存与卡顿问题，插件层不再持有地图区域邻接图（Area Graph），无法在脚本里动态计算“某条路是否被烟/火封锁然后绕道”。目前只能依赖 `bot_tactics.cfg` 的静态可达锚点 + 引擎内部 `SAFEST_ROUTE` 来近似实现分路与绕后。
4. **128-tick Listen Server 单线程主循环争抢**
   - 尽管宿主机为 Ryzen 9 7945HX（16 核 32 线程），但 Source 引擎的服务器模拟与主渲染调度仍高度集中在单核主线程上。9 个 Bot 在 128-tick 下同时交火、执行视线射线（`BotIsVisible` / `TR_TraceRay`）和骨骼矩阵解算，与客户端渲染帧（`fps_max 400`）直接争抢同一套主线程预算。
5. **CS:GO Legacy + SourceMod 1.13 的内存安全雷区**
   - SourceHook 在当前版本存在 `SDKUnhook` 释放后使用（UAF）的已知缺陷，任何在回调期内解钩的行为都会引发野指针崩溃；
   - 跨地图未加 `TIMER_FLAG_NO_MAPCHANGE` 的定时器会在 `changelevel` 后操作已回收实体；
   - `bot_stuff.smx` 必须使用完全匹配的 `spcomp.exe 1.13.0.7297` 编译，且 `botstuff.games.txt` 依赖 Windows 偏移与字节码签名。

---

## 五、下一阶段进阶迭代路线图（Level 2 建议，需确认后执行）

| 路线 | 方案 | 预期效果 | 风险/代价 |
|---|---|---|---|
| **路线 A（治本终极解）** | **拆分独立本地专用服 `srcds.exe`**：用 SteamCMD 在本机独立目录部署 CS:GO Legacy 专用服运行 9-Bot 与 SourceMod，游戏客户端只做纯净渲染 `connect 127.0.0.1` | 1. 4GB VA 裂变为 **客户端 4GB + 服务端 4GB**，彻底根治 OOM 闪退；<br>2. 服务端与客户端分别吃满 7945HX 不同物理核，CPU 卡顿与帧率撕裂大幅消失；<br>3. 换图不再崩。 | 需占用约 30 GB 磁盘空间（可用软链接复用部分 VPK）及一个启动脚本 |
| **路线 B（零成本微调，保留全部换肤与音乐盒）** | **仅清理确定无用/报错项，保留玩家功能**：<br>1. **保留** `weapons.smx`、`gloves.smx`、`csgo_weaponstickers.smx`、`musickit.smx`（保障自由切枪皮、手套、贴纸与音乐盒）；<br>2. 仅可考虑将启动即失败的 `sqlmatch.smx` 及确不需要的公服投票插件（如 `funvotes.smx`、`basevotes.smx`、`reservedslots.smx`）移入 `plugins/disabled/`；<br>3. 待排查项：目前 `csgo_weaponstickers.smx` 在 MySQL 环境下存在贴纸信息无法持久化的问题，后续可单独查 `addons/sourcemod/scripting/quasemago/csgo_weaponstickers/database.inc` 的建表/写入 SQL。 | 消除无意义启动失败报错，同时完整保留所有局内自由换肤/换音乐盒体验 | 不影响任何玩家核心功能 |
| **路线 C（AI 深度演进）** | 1. 为假打与前压剧本补充对应的 `botmimic` 道具录像；<br>2. 增加“双人补枪（Trade-Kill）”协同绑定：突破手死后 2 秒内强制附近队友以 `FASTEST_ROUTE` 拉出补枪；<br>3. 结合 `bot_death_report` 死亡位置动态触发 CT/T 转点。 | 战术配合与道具联动更接近真人 5v5 | 需逐图测试录制新 `.rec` 文件 |

---

## 六、基于反编译工具研究一代起源引擎（Source 1）的深度优化路线

CS:GO Legacy 的二进制已经永久冻结（不再更新签名），且实测扫描 [`server.dll`](file:///d:/Program%20Files%20(x86)/Steam/steamapps/common/csgo%20legacy/csgo/bin/server.dll)（11.6 MB）发现其保留了完整的 MSVC RTTI（`.?AVCCSBot`）与 19 个 `CCSBot::*`、18 个 `CNav*` 调试/VProf 字符串。配合 IDA / Ghidra 与开源的 `cstrike15_src` 对照，做深度逆向与原生层优化具有极高的确定性。

### 6.1 三大高回报逆向突破口（以及物理边界）
1. **突破口 1：AI 路径质变（最值得推送上游 `CSGOBetterBots`）**
   - **现状局限**：目前剥离了 4,200 行 `navmesh.sp`，只能靠 `bot_tactics.cfg` 手工锚点 + 引擎 `MoveTo` 驱动，新图或残局无法动态绕道。
   - **逆向方案**：直接定位 `server.dll` 里的全局 `TheNavMesh` 与 `CNavArea` 结构体偏移，以及 `CCSBot::ComputePath` / `PathCost` 虚表或函数签名。
   - **收益**：在 C++ 层（极轻量的 SourceMod Extension 或 `sourcescramble` 补丁）直接读取原版地图 `.nav` 拓扑（**零额外内存复制**，自动适配所有官方图与创意工坊图），并在 `PathCost` 回调函数里按回合剧本/烟火状态动态给某条通道加权，让原生 C++ A* 寻路自己走出真正不卡墙的假打、绕后与防直架路线。
2. **突破口 2：CPU 深度降维（先量后改，告别盲猜）**
   - **第一步实测**：进服开 9 个 Bot，在控制台跑 `vprof_on` → 对局 1 分钟 → `vprof_off` → `vprof_generate_report`，直接看 `CCSBot::Update`、`CCSBot::IsVisible`、`CCSBot::ComputePartPositions`、`CCSBot::UpdatePeripheralVision` 到底谁占大头。
   - **逆向方案**：将 `bot_stuff.sp` 中最重的多层射线/弹道模拟下沉到原生 C++ Extension（省去 SourcePawn VM 与 `SDKCall` 跨边界封送开销）；对非交火状态的 `UpdatePeripheralVision`（周围视野扫描）做错峰分帧（9 个 Bot 轮流每 2–3 帧扫一次）。
3. **突破口 3：32 位 VA“1 局半 OOM”研究（明确红线）**
   - **物理红线**：反编译再强也无法把 32 位地址空间变成 64 位，只要客户端渲染 + 服务端 + 高清皮肤全挤在 4GB 内，极限物理天花板仍在。
   - **可研究点**：逆向 `materialsystem.dll` / `datacache.dll` 在 `changelevel` 时的 `.vtf` 贴图缓存淘汰策略，确认为什么连续跑 1 局半后换图必掉连续空闲块，并验证能否在换图间隙安全触发缓存回收；但若想彻底保留全部皮肤/音乐盒并根治 OOM，**拆出独立 `srcds.exe` 双进程（路线 A）依然是零妥协的终极解**。

### 6.2 推送上游 `manicogaming/CSGOBetterBots` 的分层 PR 策略
上游仓库面向通用社区服，不能带入本地硬编码中文提示或特定指令。建议按以下顺序拆分成 3 个干净 PR 推送：
1. **PR #1（纯性能与 Bug 修复，最易合并）**：
   - `SimulateGrenade` / `SolveGrenadeToss` 算力降维 + 每 tick 全服算雷预算；
   - `GetCachedBone` 骨骼索引缓存（含 `CCSBot_GetPartPosition`）；
   - 修复捏雷 128Hz 重复下发、`IsSafe` 切刀打断下包、`Timer_EnableSwitch` 改为时间窗、剥离冗余 `navmesh.sp` 改用 `TR_TraceRayFilter` 向下射线 + `SmartBotMoveTo` 防抖、SM 1.13 编译兼容。
2. **PR #2（可配置战术导演增强，英文/翻译化）**：
   - 剥离中文硬编码，通过 `translations/` 与开关 ConVar 暴露 T/CT 回合剧本、C4 不分配给诱饵/老六、CT 绕后回防、多样化交火身法与受伤换位。
3. **PR #3（C++ Extension / `PathCost` 注入，长期王牌）**：
   - 基于 `server.dll` 逆向的零拷贝 `TheNavMesh` 读取与 `PathCost` 动态寻路加权。

---

## 7. 职业数据蒸馏接入（CounterStrike-25K → `bot_tactics.cfg` + `bot_stuff.sp`）

为解决手写战术权重过于均匀、每条线路仅 1 个静态锚点的问题，已新建独立开源工具仓库 **[`jackeyloveseven/cs-pro-tactics-distiller`](https://github.com/jackeyloveseven/cs-pro-tactics-distiller)**，离线对 NeurIPS 2026 **CounterStrike-25K**（`1k` release，8 张竞技图共 318 场 / 6,508 个职业回合）执行「零视频下载」的 DuckDB 统计蒸馏：

1. **分图 × 分经济战术先验（`pro_priors`）**：按 `full_buy` 与 `low_buy` 分别标定 10 套 T 剧本与 7 套 CT 剧本权重（总和=100），并按各图真实 `p25..median` 爆弹时间自动缩放 `exec_delay_min..exec_delay_max`（如 `de_ancient` 13.5–21.2s、`de_overpass` 21.4–28.0s）。
2. **多锚点职业站位簇（`variants`，共 171 个）**：基于 64Hz 职业坐标在已验证基线锚点 450u 范围内做 K-Means 聚类（每点至少 15 样本、间距 ≥ 90u）。
3. **跨代地图地面校验（`LoadMapTactics`）**：[bot_stuff.sp](file:///d:/Program%20Files%20(x86)/Steam/steamapps/common/csgo%20legacy/csgo/addons/sourcemod/scripting/bot_stuff.sp) 读入变体坐标时自动执行 `!TR_PointOutsideWorld()` 与 `GetGroundHeightNative()`（`|dz| <= 64u`）贴地校验，彻底规避 CS2 ↔ CS:GO Legacy 局部掩体差异导致的卡墙，运行时 CPU 增量接近 **0%**。

---

## 8. 2026-12-23 20:02 闪退复盘与队友中文语音报点

### 8.1 `2026-12-23 20:02` 闪退复盘与 `bot_inventory.sp` 守卫补齐
- **转储取证**（`crash_csgo.exe_20261223200245_1.dmp`，`de_inferno`，Uptime `1455.2s` / 24.25m）：
  - `freeVirtualMem = 661.34 MB`（已彻底排除 4GB VA OOM）；
  - 真实崩溃点为 `0xc0000005`（读取 `0x0000037c`）位于 `metamod.2.csgo.dll+0x9df3`（`CSourceHookImpl::EndContext` 上下文栈下溢归 0），调用源为 `sourcemod.2.csgo.dll+0x10a2a`（`GameFrame` 收尾）；
  - 检查 PE 版本确认当前 `metamod.2.csgo.dll` 为 **`2.0.0-dev+1389`**（与 CS2 共享开发主干，而非 CS:GO 传统 1.11/1.12 稳定分支）。
- **代码加固**：补齐 [bot_inventory.sp](file:///d:/Program%20Files%20(x86)/Steam/steamapps/common/csgo%20legacy/csgo/addons/sourcemod/scripting/bot_inventory.sp) 中 `OnTakeDamageAlive` 与 `Timer_MapWeaponEquipped` 两处遗漏的 `!IsFakeClient` 守卫并重新编译（`SPCOMP_EXIT=0`）。
- **后续观察点**：若后续仍偶发 `metamod.2.csgo.dll+0x9df3`，建议将 `addons/metamod/bin/metamod.2.csgo.dll` 替换为 CS:GO Source 1 稳定版 `1.11` / `1.12`。

### 8.2 队友阵亡中文语音报点系统（`bot_death_report.sp` v2.0）
- **分图中文俗称消歧**：结合地图名与 `m_szLastPlaceName` 精准区分同英文名不同俗称（如 Mirage `Catwalk→B小` vs Dust2 `Catwalk→A小`、Mirage `Apartments→B二楼` vs Inferno `Apartments→A二楼`、以及 `VIP`、`跳台`、`拱门`、`铁板`、`K1秘道`、`小黑屋`、`甜甜圈`、`香蕉道`、`大坑` 等）。
- **敌方视角与残血提醒**：优先读取击杀者所在点位，并在对方残血（`1..35 HP`）时标红提示 `大残 XX HP!`。
- **44.1 kHz 流式语音**：共 47 个国服标准点位 × 2 组男声（`94` 个 MP3，经 `ffmpeg` 转码为 `44100 Hz / mono / 128 kbps`），通过 `*bot_callouts/<key>_v<1|2>.mp3` 磁盘流式播放（`1.2s` 防叠音冷却）。
- **常用控制台指令**：`sm_callout_test [key]`、`sm_callout_volume 0.85`、`sm_callout_voice 1/0`、`sm_callout_teamonly 1/0`。
