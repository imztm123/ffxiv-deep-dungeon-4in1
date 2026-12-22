# 深宫兜底四合一 · Deep_Dungeon_4in1

FF14 国服**深层迷宫（深宫）** 用的兜底辅助脚本，基于 `SomethingNeedDoing`（Lua）。一个脚本打包四个小功能：

- 🏃 **自动冲刺** —— 没有冲刺状态就自动 `/ac 冲刺`
- 🧪 **自动吃药** —— 血量低于阈值自动喝恢复药
- 📦 **埋藏宝藏兜底** —— 宝藏卡住没开？自动 `/stp` 过去开掉
- 🗺️ **深宫地图识别** —— 进入未收录层段自动打印地图编号

> ⚠️ **需要配合 [MiniToolbox_Combat](https://github.com/imztm123/ZTMminitools) 与 [XTP（XteleportOnline）](https://github.com/imztm123/ffxiv-snd-tp-speedrun-dungeons) 使用**，可以**大幅提高挖宝效率，避免因为各种问题导致的卡顿**（过图黑屏误操作、卡在宝箱前、亲信/位移不同步、冲刺断档等）。

---

## 📝 更新日志

### v1.2.2（稳定优化版）

- **大幅降低挂机闪退可能**：不再每 0.5 秒遍历整张图的全部对象；跳过前面小怪扎堆的对象槽位（`ChestScanStartIndex = 200`），只盯后面刷箱子的区域；没发现箱子时放慢到 1.5 秒扫一眼；每次扫描后立即清理，减少切图后失效引用堆积；血量与坐标读取改为更稳妥的 `pcall` 方式。
- **修复读条/开箱导致 15 秒不吃药**：把「黑屏过图」和「平时读条放技能、摸箱子」两类阻塞拆开；普通读条/交互不再锁吃药，读条结束且血量掉了立刻能喝药。
- **同副本切楼层更快恢复吃药**：只有刚进副本（新地图编号）才等 15 秒（`ZoneChangePotionDelay`，防等级同步误吃）；副本内正常切楼层落地只等 3 秒（`FloorChangePotionDelay`）。
- **喝药调用报错不再傻等一分多钟**：`item:Use()` 调用失败时只等 2 秒（`PotionFailRetry`）就重试，成功才进入 67 秒冷却。
- **长时间挂机更轻快**：去掉每半秒反复制造多余内存垃圾的写法，降低后台负担。

---

## 🧩 这是什么

挖宝 / 刷深宫的时候，经常遇到这几类"卡顿"：

1. **过图黑屏 / 剧情 / 读条 / 骑坐骑** 期间乱按技能，药吃掉了、冲刺进了 CD、传送被吞；
2. **埋藏宝藏** 站在脸上却打不开（被怪挡、被主脚本抢了交互、站位偏了一点），一直干等；
3. **没血了** 不会自己喝药，被小怪磨死；
4. **进到没见过的深宫层段**，不知道地图 ID 是多少，没法配白名单。

这个脚本就是给主脚本（挖宝 / 刷宝脚本）**兜底**的：主脚本管路线，它管"意外状况"。四个功能互相独立，`Config` 里可以单独开关。

---

## ⚠️ 依赖清单（缺一不可）

| 依赖 | 说明 |
| --- | --- |
| **FF14 国服客户端** | 国服中文客户端 |
| **SomethingNeedDoing（SND）** | 已针对 **v15.20** 接口适配；宏类型选 `Lua` |
| **MiniToolbox_Combat** | 我做的插件（作者 LeftEarbud）。提供地宫模式（`/mtc-deep` 遁地参数 -7）、`/mtc` 面板等工具箱功能，是挖宝效率的核心。还可以黑掉冲刺CD。**必须安装** |
| **XTP（XteleportOnline）** | 提供 `/stp` 坐标瞬移。本脚本的「埋藏宝藏兜底」靠它飞到宝箱上开箱。**必须安装** |
| **ACR** | 主刷本 / 挖宝脚本需要；本兜底脚本不依赖，但建议都开着 |

### 安装 MiniToolbox_Combat

1. 游戏内 `/xlplugins` → 设置 → **第三方插件**
2. 添加仓库地址：
   ```text
   https://raw.githubusercontent.com/imztm123/ZTMminitools/main/pluginmaster.json
   ```
3. 保存后到「所有插件」搜 **Mini Toolbox_Combat** 安装即可（作者 LeftEarbud，当前 v1.2.3）

> 快捷指令：`/mtc` 打开面板，`/mtc-deep` 进入地宫模式（遁地参数 -7），`/mtc-ground` 回到地面。

---

## ✨ 四个功能（`Config` 里可单独开关）

### 1. 🏃 自动冲刺（`EnableSprint`）

- 没有冲刺类状态时自动 `/ac 冲刺`
- 冷却 `SprintCooldown = 1.2` 秒
- 已带冲刺 / 移速类状态（50、4709、4385、3125、2997、2996、1548）时不会重复按
- 解除黑屏 / 交互后要等 `UnblockSprintDelay = 0.5` 秒才按，避免刚落地就被吞

### 2. 🧪 自动吃药（`EnablePotion`）

- 血量百分比低于 `HpThreshold = 75` 时自动使用背包里的恢复药（`PotionItemId = 47701`，逸级恢复药）
- 冷却 `PotionCooldown = 67.0` 秒（按药 CD 留了余量）
- **进本保护**：刚进入新地图 / 新层段时等 `ZoneChangePotionDelay = 15.0` 秒才判断吃药（防等级同步还没生效时误吃）
- **切楼层恢复**：同一副本内黑屏过图 / 切楼层恢复后，等 `FloorChangePotionDelay = 3.0` 秒恢复吃药判断
- 平时读条、放技能、摸箱子等「动作阻塞」不再重置吃药计时，阻塞结束且血量低于阈值可立刻喝药
- 喝药调用报错（`item:Use()` 失败）只等 `PotionFailRetry = 2.0` 秒就重试；成功才进入 67 秒冷却
- 读取血量依次尝试 `Entity.Player.HealthPercent` → `Player.CurrentHp` / `Player.MaxHp`，都读不到时显示「未读到」

### 3. 📦 埋藏宝藏兜底（`EnableChest`）

- 扫描对象表中 `DataId == 2007543`（「埋藏的宝藏」）且可交互的宝箱，取距离最近的一个
- **降低开销**：默认从对象槽位 `ChestScanStartIndex = 200` 开始扫（跳过前面小怪 / 召唤物扎堆的区域，对象列表不足 200 个时从头扫）；没发现箱子时每 `ChestScanInterval = 1.5` 秒扫一次，发现箱子后每轮（0.5 秒）跟踪；每次扫描后清理一次
- 发现后先等 `ChestStuckDelay = 2.0` 秒再出手——**防止和主脚本抢操作**（想立刻处理就改成 `0`）
- 只要没被开掉，就自动处理：`/stp` 传到箱子上 → 选目标 → `Interact()` 开箱（失败回退 `/interact`）
- 开箱后等 0.8 秒再复查目标附近（4 米内）还有没有这个箱子；没有了就算处理完，继续监控下一个
- 没开成的话等 `ChestRetryCooldown = 1.0` 秒再试
- 检测半径 `ChestMaxDistance = 100.0` 米；`EnableChest = false` 时完全不碰对象表

### 4. 🗺️ 深宫地图识别（`PrintZoneId`）

- 进入未收录的深宫层段时，聊天框自动打印：
  ```text
  [深宫助手] 发现未收录深宫地图，可加入白名单：[1234] = true,
  ```
- 把打印出来的编号照格式填进 `AllowedTerritories` 即可

---

## 🛡️ 安全 / 状态检测（防卡顿的核心）

脚本**只在真正的深宫里动作**，其它地方一律不动：

- **深宫判断**：`Svc.Condition[79]`（在深层迷宫内）为真；`StrictTerritoryCheck = true` 时还要求地图 ID 在 `AllowedTerritories` 白名单里（默认只允许 `1283` —— 朝圣交错路 21~30 层）
- **过图 / 场景阻塞**（`ZONE_BLOCK_IDS`，命中任意一条就全部停手并清空宝箱追踪，恢复后按进本 / 切楼层延迟恢复吃药）：

  | Condition | 状态 |
  | --- | --- |
  | 33 | 传送动画 |
  | 35 | 过场事件 |
  | 45 | 黑屏过图 |
  | 51 | 切图过渡 |
  | 78 | 观看剧情 |

- **动作阻塞**（`ACTION_BLOCK_IDS`，只暂停本轮动作，不重置吃药 / 冲刺的恢复计时）：

  | Condition | 状态 |
  | --- | --- |
  | 2 | 倒地 |
  | 4 | 骑坐骑 |
  | 25 | 占用 |
  | 27 | 读条咏唱 |
  | 31 | 事件占用 |
  | 32 | 任务 / 开箱交互 |

- **玩家可用检查**：`Player.Available` 为假时也视为过图阻塞
- **宝箱追踪**：按坐标 key 跟踪，同一位置重新出现会重置计时；过图阻塞期间清空追踪、宝箱计时重新开始
- **主循环**：每 `TickInterval = 0.5` 秒检查一次

> 正是这套「动作阻塞只停手、过图阻塞才重置吃药 + 进本 15 秒 / 切层 3 秒恢复」，配合 MiniToolbox_Combat + XTP，能避免过图 / 交互瞬间乱按导致的冲刺断档、药被吞、传送失败，同时不再因为读条或开箱锁死吃药，从而**大幅提高挖宝效率**。

---

## 📥 导入方式

### 方式一：GitHub URL 导入（推荐）

1. 打开 `SomethingNeedDoing` → 新建宏 → `Type` 选 **`Lua`**
2. 展开 **Optional: Import from Github**，粘贴：
   ```text
   https://github.com/imztm123/ffxiv-deep-dungeon-4in1/blob/main/Deep_Dungeon_4in1.lua
   ```
3. 点 **`Create`**；以后更新点工具栏右侧的 🔔 即可

### 方式二：手动复制粘贴

点开仓库里的 `Deep_Dungeon_4in1.lua`，`Raw` 后全选复制，粘贴进一个 `Lua` 类型的 SND 宏保存。

> 提示：SND 编辑器里如果只看到 Author / Version / GitHub URL / Trigger Events 这些设置、看不到代码，是工具栏最右边的 **⚙ 齿轮（Settings）** 被按下了，再点一下齿轮就回到代码区。

---

## ▶️ 使用

1. 确认 **MiniToolbox_Combat** 已安装并打开地宫模式（`/mtc-deep`），**XTP** 已启用
2. 在 SND 里分别运行**主刷宝脚本**和本**兜底脚本**（两个宏各点一次播放，可同时跑）
3. 启动时聊天框会自检一行：
   ```text
   [深宫助手] 已启动 | 地图=1283(深宫:true/允许:true) | 血量=100.0%(... ) | 药品=已找到(高品质)
   ```
4. 进到新层段看聊天框有没有打印 `发现未收录深宫地图`，有就复制编号加进 `AllowedTerritories`
5. 其余无需干预

---

## ⚙️ 配置区

```lua
local Config = {
    -- 功能开关（想关哪个直接改 false）
    EnableSprint = true,
    EnablePotion = true,
    EnableChest  = true, -- 如果主插件开埋藏宝藏本身不卡，改成 false 彻底不碰对象表最稳
    PrintZoneId  = true, -- 进到未收录的深宫层段时，自动在聊天框打印地图编号

    -- 地图限制
    StrictTerritoryCheck = true,
    AllowedTerritories = {
        [1283] = true, -- 朝圣交错路 21~30 层
    },

    -- 自动冲刺设置
    SprintCooldown = 1.2,
    SprintSkipStatusIds = {
        [50]   = true, -- 普通冲刺
        [4709] = true,
        [4385] = true,
        [3125] = true,
        [2997] = true,
        [2996] = true,
        [1548] = true,
    },

    -- 自动吃药设置
    PotionItemId       = 47701, -- 逸级恢复药基础编号
    HpThreshold        = 75,    -- 低于这个血量百分比自动喝药
    PotionCooldown     = 67.0,  -- 喝药后冷却间隔（秒）
    PotionFailRetry    = 2.0,   -- 调用喝药报错时的重试间隔（秒）

    -- 埋藏宝藏兜底设置
    ChestDataId         = 2007543, -- 已踩出的“埋藏的宝藏”编号
    ChestScanStartIndex = 200,     -- 跳过 0~199 的战斗单位槽位，只扫后面的事件物体区
    ChestScanInterval   = 1.5,     -- 平时每隔几秒扫一次对象表
    ChestStuckDelay     = 2.0,     -- 发现宝箱后等几秒再出手
    ChestMaxDistance    = 100.0,   -- 检测半径（米）
    ChestRetryCooldown  = 1.0,     -- 没开成时隔几秒再试

    -- 循环节奏与恢复缓冲
    TickInterval           = 0.5,  -- 主循环间隔（秒）
    UnblockSprintDelay     = 0.5,  -- 结束过图/读条/交互后缓冲多久再按冲刺
    ZoneChangePotionDelay  = 15.0, -- 刚进新地图/新层段后缓冲多久再吃药（防等级同步误吃）
    FloorChangePotionDelay = 3.0,  -- 同地图内踩传送切楼层后的吃药缓冲（秒）
}
```

---

## 🔗 相关仓库

- **主库 · SND TP 瞬移速刷副本脚本合集**（77 / 89 / 90 / 91 / 93 / 95 / 100 级脚本 + 通用模板）
  https://github.com/imztm123/ffxiv-snd-tp-speedrun-dungeons
- **MiniToolbox_Combat 分发仓库（ZTMminitools）**
  https://github.com/imztm123/ZTMminitools
- 新月岛自动脚本：https://github.com/imztm123/ffxiv-occult-crescent-auto-snd-scripts
- vnavmesh 防卡死汉化版：https://github.com/imztm123/ffxiv_vnavmesh-unstuck-CN

---

## 📌 说明

- 本脚本是**兜底助手**，不是主刷宝脚本。主路线交给主脚本，它只处理"卡住 / 没血 / 过图 / 未知层段"。
- 与主脚本并行时，建议保留 `ChestStuckDelay`（默认 2 秒），让主脚本先自己开箱，它开不动了兜底再上。
- 副本 ID / 物品 ID 随游戏版本变动，大版本更新后可能需要自行校准 `AllowedTerritories`、`PotionItemId`、`ChestDataId`。
- 使用任何自动化工具均有不可预知风险，请自行评估并承担相应后果。
