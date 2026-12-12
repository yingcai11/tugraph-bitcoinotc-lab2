# 区块链与数字货币 · 实验二（作业 2）

## 基于路径查找算法的比特币场外交易（BitcoinOTC）信任背书链追踪与风险路径甄别

> **课程**：区块链与数字货币（实验 2：图算法与社交网络分析）  
> **选用算法**：路径查找算法（TuGraph-Cypher `algo.shortestPath`、`algo.allShortestPaths` 结合有向带权路径审计）  
> **实验数据集**：Stanford SNAP — Bitcoin OTC Trust Weighted Signed Network（`soc-sign-bitcoinotc`，5,881 节点，35,592 条有向带权信任边）  
> **实验平台**：TuGraph v4.5.2（阿里云计算巢部署，Web 前端图查询与图谱可视化）  
> **完整代码**：[queries.cypher](./queries.cypher)

---

## 一、问题设计与实际意义

### 1.1 数据集背景

**BitcoinOTC** 是一个匿名比特币场外交易（Over-The-Counter, OTC）平台构建的**有向带权带符号信任网络（Signed Directed Web of Trust）**：
- **节点（`user`）**：平台上的匿名交易员，共 **5,881** 个；
- **有向边（`rate`）**：交易员之间的信用评分关系 `src -> dst`，共 **35,592** 条，每条边包含评分 `rating ∈ [-10, +10]`（不含 0）及评分时间戳 `time`：
  - 正向信任边（`rating > 0`）：**32,029** 条（占 **89.99%**），`+10` 代表完全信任；
  - 负向警告/差评边（`rating < 0`）：**3,563** 条（占 **10.01%**），`-10` 代表确认欺诈/极度不信任。

### 1.2 核心问题设计

在去中心化、匿名化的比特币 OTC 场外交易市场中，既没有传统银行托管，也缺乏中心化清算机构兜底。当一名高信誉交易员准备与一名**从未直接交易过的陌生对手方**进行大额成交时，往往需要借助“熟人的熟人”进行信用背书。围绕**路径查找算法**，本实验设计以下三个层层递进的核心问题：

1. **最短信任链发现（`algo.shortestPath`）**：两名无直接交易历史的交易员之间是否存在最短关联路径？相隔几跳？
2. **多路径风险盲区甄别（`algo.allShortestPaths` + 边权审计）**：当两人之间存在多条等长最短路径时，仅依赖单一最短路径是否会漏掉潜在欺诈预警？如果在最短路径中穿过了恶意节点（如出现 `-10 → +10` 的负正混杂链），无权路径算法会产生怎样的误判？
3. **多跳纯正向可信路径筛选**：在 3 跳及以上的远程信用传导中，如何结合最短跳数定界与全链路正向评分过滤，为交易风控系统提供安全、可解释的担保链推荐？

### 1.3 实际意义

- **OTC 事前风控与反欺诈**：在匿名加密资产场外交易中，通过查询对手方的全部最短信任链，可以在交易前快速暴露“表面有熟人背书、实则被多位中间人打过差评”的高危对手方，显著降低违约与跑路风险。
- **弥补传统无权最短路径的业务缺陷**：金融与区块链网络大多兼具**方向性**与**正负符号权重**。本实验以真实交易数据证明，在带符号信任网络中必须将拓扑最短路径与方向约束、最小边权瓶颈（Bottleneck Trust）结合使用，才能避免误信经过黑名单节点的“伪信任链”。
- **支撑链上/链下合规溯源**：该查询范式同样可迁移至比特币链上资金追踪、洗钱关联距离测算（评估正常地址距离已知非法地址的最短跳数）等监管科技（RegTech）场景。

---

## 二、实验原理与详细步骤

### 2.1 实验原理

#### 1. 无权最短路径与全部最短路径（BFS）
TuGraph 内置的 `algo.shortestPath(x, y)` 与 `algo.allShortestPaths(x, y)` 在无权场景下基于**广度优先搜索（BFS）**逐层向外扩展：
- 从起点 $x$ 出发按跳数 $d = 0, 1, 2, \dots$ 逐层遍历，首次触达终点 $y$ 时的层数即为最短跳数 $d_{\min}(x, y)$，单次搜索时间复杂度为 $O(|V| + |E|)$；
- **`algo.shortestPath(x, y)`** 在发现第一条最短路径后即返回其节点数 `nodeCount`、总代价 `totalCost` 和路径对象 `path`；
- **`algo.allShortestPaths(x, y)`** 记录每一层的前驱节点集合，在到达最小层数后通过回溯输出所有长度为 $d_{\min}(x, y)$ 的最短路径（`nodeIds`, `relationshipIds`, `cost`）。

#### 2. 带符号信任网络的瓶颈风险评估
设一条由 $x$ 到 $y$ 的 $k$ 跳有向信任路径为 $P = (v_0 \xrightarrow{r_1} v_1 \xrightarrow{r_2} \dots \xrightarrow{r_k} v_k)$，仅用跳数 $k$ 或总评分 $\sum_{i=1}^k r_i$ 无法区分“全程正向背书”与“正负抵消的伪信任链”。因此引入**瓶颈信任度（Bottleneck Trust）**：

$$
T_{\min}(P) = \min_{1 \le i \le k} r_i
$$

只有当路径满足**方向一致**（逐跳出边 $v_{i-1} \to v_i$）且 **$T_{\min}(P) > 0$** 时，才视为有效正向信任背书链；若 $T_{\min}(P) < 0$，则该路径携带明确的风险警告信号。

---

### 2.2 实验环境搭建与数据导入

#### 1. 部署 TuGraph v4.5.2 实例
通过阿里云计算巢「服务目录 → TuGraph高性能图数据库（免费试用）」创建 7 天试用实例 `tugraph-lab2`（规格 `ecs.r6.xlarge`，地域 `cn-hangzhou`），部署成功后通过 `http://<公网IP>:7070` 登录 TuGraph Web 前端，经 `CALL dbms.system.info()` 确认内核版本为 **TuGraph v4.5.2**。

![计算巢部署成功](images/01_computenest_deployed.png)

#### 2. 创建图项目与 Schema
在 TuGraph Web 端新建空白图项目 `bitcoinotc`，进入「图查询 → 语句查询」执行以下 Cypher DDL 建立点类型 `user` 与边类型 `rate`（注：BitcoinOTC 时间戳最大为 `1453684323`，字段 `time` 设为 `INT64` 以避免溢出）：

```cypher
CALL db.createVertexLabel('user', 'id', 'id', 'INT32', false);
CALL db.createEdgeLabel('rate', '[]', 'rating', 'INT32', false, 'time', 'INT64', false);
```

#### 3. 全量导入 CSV 与数据核验
将预处理拆分好的点表 `user.csv`（表头 `id`，5,881 行）和边表 `rate.csv`（表头 `src,dst,rating,time`，35,592 行）通过「图构建 → 数据导入」全量导入：
- `user.csv`：总共 5,881 条 / 插入 5,881 条 / 更新 0 / 错误 0 / 冲突 0；
- `rate.csv`：总共 35,592 条 / 插入 35,592 条 / 更新 0 / 错误 0 / 冲突 0。

执行点边总数核验查询（切换至左下角「表格文本」视图确认结果）：

```cypher
MATCH (n:user)
WITH count(n) AS vertex_count
MATCH ()-[r:rate]->()
RETURN vertex_count, count(r) AS edge_count
```

![全量数据导入与计数核验](images/02_count_verification.png)

核验结果显示 `vertex_count = 5881`、`edge_count = 35592`，与原始数据集完全一致。

---

### 2.3 实验一：定位全网高信誉与高风险锚点节点

为了使路径查找具备真实的金融业务语境，先通过聚合查询定位 BitcoinOTC 全网累计信誉最高的头部交易员与被差评次数最多的恶意/高风险账号：

```cypher
-- 1) 累计获评总分 Top 5 核心高信誉交易员
MATCH ()-[r:rate]->(u:user)
RETURN u.id AS user_id, count(r) AS in_degree, sum(r.rating) AS total_rating
ORDER BY total_rating DESC LIMIT 5;

-- 2) 获负评次数 Top 5 高风险交易员
MATCH ()-[r:rate]->(u:user)
WHERE r.rating < 0
RETURN u.id AS user_id, count(r) AS neg_count, sum(r.rating) AS neg_rating_sum
ORDER BY neg_count DESC LIMIT 5;
```

**TuGraph 实际运行结果**：

| 类别 | `user_id` | 获评边数 / 负评次数 | 累计评分 / 负评总分 | 角色定位 |
| :--- | :---: | :---: | :---: | :--- |
| **高信誉核心 Top 1** | **2642** | 412（411 正 / 1 负） | **+1041** | 全网第一信誉枢纽（本次主查询起点） |
| 高信誉核心 Top 2 | 35 | 535（535 正 / 0 负） | +1016 | 零差评高活跃核心节点 |
| 高信誉核心 Top 3 | 1 | 226（226 正 / 0 负） | +801 | 早期创始核心交易员 |
| **高信誉核心 Top 4** | **7** | 216（216 正 / 0 负） | **+614** | 零差评高信誉节点（3 跳实验起点） |
| **高风险节点 Top 1** | **3744** | **75 次负评** | **-725** | 全网头号高风险/恶意交易员 |
| 高风险节点 Top 2 | 2028 | 45 次负评 | -342 | 争议型高频差评节点 |
| 高风险节点 Top 3 | 1383 | 45 次负评 | -338 | 典型负信誉风险节点 |

---

### 2.4 实验二：单一最短路径查找（`algo.shortestPath`）与“盲区陷阱”

假设全网第一高信誉交易员 **`user 2642`** 拟与无直接交易记录的陌生交易员 **`user 2898`** 开展场外交易，首先调用课程 PPT 第 5 页标准的 `algo.shortestPath` 查询最短信任链：

```cypher
MATCH (x:user {id: 2642}), (y:user {id: 2898})
WITH x, y
CALL algo.shortestPath(x, y)
YIELD nodeCount, totalCost, path
RETURN nodeCount, totalCost, path
```

**运行结果截图**：

![algo.shortestPath 单一最短路径结果](images/03_algo_shortestPath_2642_2898.png)

**结果解读**：
- 返回 `nodeCount = 3`、`totalCost = 2`，说明 `2642` 与 `2898` 之间存在 **2 跳**最短路径；
- 返回路径为 `[V[2587], E[2587_2247_0_0_0], V[2247], E[2247_2840_0_0_0], V[2840]]`。这里 `V[...]` 是 TuGraph 内部存储顶点 ID（`vid`），按导入顺序映射回业务属性 `user.id` 对应为：
  - `V[2587]` → `user 2642`（起点）
  - `V[2247]` → `user 2296`（中间担保人）
  - `V[2840]` → `user 2898`（终点）
- 该条路径的两段历史评分分别为 **`+3`** 和 **`+6`**（累计 `+9`）。**如果交易员仅依据 `algo.shortestPath` 返回的这一条路径做决策，很容易误判 `2898` 是高度可信的交易对手！**

---

### 2.5 实验三：全量最短路径（`algo.allShortestPaths`）、风险拆解与图谱可视化

#### 场景 A：揭露 `2642 → 2898` 单一最短路径背后的 3/4 负评预警

为避免单一路径盲区，继续调用 `algo.allShortestPaths(x, y)` 枚举 `2642` 与 `2898` 之间的全部最短路径：

```cypher
MATCH (x:user {id: 2642}), (y:user {id: 2898})
WITH x, y
CALL algo.allShortestPaths(x, y)
YIELD nodeIds, relationshipIds, cost
RETURN nodeIds, relationshipIds, cost
```

**运行结果截图**：

![algo.allShortestPaths 全量最短路径结果](images/04_algo_allShortestPaths_2642_2898.png)

**关键平台现象观察**：
- `algo.allShortestPaths` 返回了 **14 条** `cost = 2` 的路径，涉及 4 个不同的中间节点（内部 `vid` 分别为 `2247`、`2338`、`3204`、`1907`）；
- 之所以出现 14 条而非 4 条，是因为 **TuGraph 4.5.2 的双参数 `algo.allShortestPaths(x, y)` 默认按无向图遍历**，当两点间存在双向互评边时，会将不同边方向组合（如 `2247→2587` 与 `2587→2247`）全部列出。

为了在真实 OTC 场景中严格遵循**有向信任传递方向**（`2642` 评价中间人 `m`，且中间人 `m` 评价目标 `2898`）并查看具体评分，结合 `cost = 2` 的定界结果执行有向评分明细查询：

```cypher
MATCH (x:user {id: 2642})-[r1:rate]->(m:user)-[r2:rate]->(y:user {id: 2898})
RETURN x.id AS src, m.id AS mid, y.id AS dst,
       r1.rating AS r1_rating, r2.rating AS r2_rating,
       (r1.rating + r2.rating) AS total_rating
ORDER BY r2_rating DESC
```

**表格文本运行结果截图**：

![2642到2898四条有向最短路径风险明细](images/05_risk_table_2642_2898.png)

**TuGraph「点边视图」图谱可视化截图**（执行 `MATCH p=(x:user {id: 2642})-[r1:rate]->(m:user)-[r2:rate]->(y:user {id: 2898}) RETURN p`）：

![2642到2898点边视图图谱可视化](images/06_graph_visual_2642_2898.png)

**结果含义与风控结论**：

| 路径编号 | 信任传递路径（`src → mid → dst`） | `r1_rating` | `r2_rating` | 瓶颈值 $T_{\min}$ | 风险判定 |
| :---: | :---: | :---: | :---: | :---: | :--- |
| 1 | `2642 → 2296 → 2898` | `+3` | `+6` | `+3` | 正向背书（正是 `algo.shortestPath` 唯一返回的那条） |
| 2 | `2642 → 1953 → 2898` | `+3` | **`-1`** | **`-1`** | 轻度风险预警 |
| 3 | `2642 → 3273 → 2898` | `+1` | **`-5`** | **`-5`** | 中度风险预警 |
| 4 | `2642 → 2388 → 2898` | `+1` | **`-10`** | **`-10`** | **极高风险/欺诈预警（最高级别差评）** |

- **核心发现**：`2642` 信任的 4 位中间人中，高达 **3 位（75%）** 对 `2898` 给出了负评，其中 `2388` 直接打出了代表欺诈的 **`-10`** 分！
- **业务价值**：这一真实案例直观证明了**单一最短路径在金融风控中的致命缺陷**——`algo.shortestPath` 恰好落在了唯一一条正向路径 `2642→2296→2898` 上，完全掩盖了另外 3 条红色警报；只有结合 `algo.allShortestPaths` 与有向边权审计，才能识别出高危对手方。

---

#### 场景 B：`2642 → 493` 中暴露“头号恶意节点 `3744`”的伪信任链陷阱

进一步考察 `user 2642` 到 `user 493` 的最短路径。调用 `algo.allShortestPaths(x, y)` 返回 18 条 `cost = 2` 的无向组合，随后展开其全部 5 条严格有向 2 跳路径的评分明细：

```cypher
MATCH (x:user {id: 2642})-[r1:rate]->(m:user)-[r2:rate]->(y:user {id: 493})
RETURN x.id AS src, m.id AS mid, y.id AS dst,
       r1.rating AS r1_rating, r2.rating AS r2_rating,
       (r1.rating + r2.rating) AS total_rating
ORDER BY r1_rating ASC
```

**运行结果截图**：

![2642到493路径中发现头号恶意节点3744](images/07_scammer_path_2642_493.png)

**结果含义与风控结论**：
- 5 条等长最短路径中，有 4 条为正向背书（最强为 `2642 --(+5)--> 3219 --(+4)--> 493`，总分 `+9`）；
- 但第 1 行路径 `2642 --(-10)--> 3744 --(+10)--> 493` 极具警示意义：
  - 中间节点 `3744` 正是实验一查出的**全网差评第一高风险节点（75 次负评）**；
  - `2642` 曾给 `3744` 打出最低分 **`-10`**，而 `3744` 却给 `493` 打了满分 **`+10`**，导致路径累计总分 `total_rating = 0`（看似中性，实为“我极度不信任的骗子强烈推荐了对方”）；
- **业务价值**：验证了仅依赖路径跳数甚至“路径总评分求和”都会在带符号网络中失真，风控规则必须针对每一跳施加 **`r.rating > 0`（即 $T_{\min}(P) > 0$）** 的逐跳瓶颈过滤，并排查目标是否与头号黑名单存在高分互推关系。

---

### 2.6 实验四：三跳远程信任传导与纯正向路径过滤（`7 → 760`）

针对无 1~2 跳关联的远距离节点对（如零差评核心交易员 **`user 7`** 与 **`user 760`**），先用 `algo.allShortestPaths(x, y)` 快速定界最短跳数为 **`cost = 3`**（无向组合共 40 条），再通过有向 3 跳查询与纯正向过滤筛出可信背书链：

```cypher
-- 1) 展开全部 5 条有向 3 跳路径
MATCH (x:user {id: 7})-[r1:rate]->(m1:user)-[r2:rate]->(m2:user)-[r3:rate]->(y:user {id: 760})
RETURN x.id AS src, m1.id AS hop1, m2.id AS hop2, y.id AS dst,
       r1.rating AS r1, r2.rating AS r2, r3.rating AS r3,
       (r1.rating + r2.rating + r3.rating) AS sum_rating
ORDER BY sum_rating DESC;

-- 2) 引入全链路正向过滤（WHERE r1.rating > 0 AND r2.rating > 0 AND r3.rating > 0）
MATCH (x:user {id: 7})-[r1:rate]->(m1:user)-[r2:rate]->(m2:user)-[r3:rate]->(y:user {id: 760})
WHERE r1.rating > 0 AND r2.rating > 0 AND r3.rating > 0
RETURN x.id AS src, m1.id AS hop1, m2.id AS hop2, y.id AS dst,
       r1.rating AS r1, r2.rating AS r2, r3.rating AS r3,
       (r1.rating + r2.rating + r3.rating) AS sum_rating
ORDER BY sum_rating DESC;
```

**TuGraph 实际运行对比结果**：

| 路径（`src → hop1 → hop2 → dst`） | `r1` | `r2` | `r3` | `sum_rating` | 过滤结果 |
| :---: | :---: | :---: | :---: | :---: | :--- |
| `7 → 540 → 475 → 760` | `+3` | `+10` | `+4` | **`+17`** | **保留（最优纯正向 3 跳背书链）** |
| `7 → 540 → 626 → 760` | `+3` | `+10` | `+3` | `+16` | 保留 |
| `7 → 540 → 835 → 760` | `+3` | `+2` | `+5` | `+10` | 保留 |
| `7 → 266 → 475 → 760` | `+2` | `+3` | `+4` | `+9` | 保留 |
| `7 → 1281 → 1843 → 760` | `+1` | `+2` | **`-5`** | `-2` | **自动剔除（末端存在 `-5` 负评风险）** |

由此形成了可直接在生产风控中复用的两阶段查询范式：**先用 `algo.allShortestPaths` 毫秒级定界最短拓扑距离 $k$，再用 $k$ 跳有向 Cypher 施加逐跳正评约束并按综合信任度排序**。

---

## 三、学习和使用 TuGraph 平台的感受

通过本次在阿里云计算巢上从零重建 TuGraph v4.5.2 实例、导入全量 BitcoinOTC 数据集并完成多组路径查找与风险分析实验，我对图数据库与 TuGraph 平台有了以下切身体会：

1. **云端部署便捷，多跳图查询性能优势明显**
   - 依托阿里云计算巢的 7 天免费试用，无需在本地配置 Docker 或编译 C++ 依赖，几分钟即可获得带公网 Web 前端、Bolt 与 RPC 端口的完整 TuGraph v4.5.2 环境。
   - 在 5,881 个节点、35,592 条边的真实交易网络上，无论是内置 C++ 实现的 `algo.shortestPath` / `algo.allShortestPaths`，还是 2~3 跳的 Cypher 模式匹配与聚合排序，均在毫秒级返回结果；相比传统关系型数据库做多表自连接（Self-JOIN）时的指数级开销，图数据库在关系深度挖掘上的优势非常直观。

2. **真实踩坑中深化了对算法行为与平台细节的理解**
   - **内置路径算法的默认语义需仔细核验**：本次实操中发现，TuGraph 4.5.2 双参数调用 `algo.shortestPath(x, y)` 和 `algo.allShortestPaths(x, y)` 默认按**无向图**遍历，且结果返回的是内部存储 ID（如 `V[2587]`、`E[2587_2247_0_0_0]`）而非业务主键 `user.id` 与边属性 `rating`。在实际金融/区块链分析中，不能直接拿算法输出当最终结论，必须配合有向 Cypher 还原业务 ID、限定出边方向并核查边权符号。
   - **强类型 Schema 与 DDL 建模更稳妥**：在「图构建」可视化建模页曾遇到主键下拉框置灰的问题，改在「语句查询」中直接运行 `CALL db.createVertexLabel` / `CALL db.createEdgeLabel` 反而一步到位；同时 `time` 时间戳字段必须设为 `INT64`（用 `INT32` 会溢出），这提醒我们在图数据导入前一定要做好字段值域检查。
   - **Web 前端可视化与结果展示仍有提升空间**：执行标量或算法查询时，页面默认停留在「点边视图」导致界面看似空白，必须手动切换到左下角「表格文本」才能看到数据；此外「点边视图」画布默认仅在节点和边上显示 Schema 标签（`user`、`rate`），需要逐个点击才能在右侧抽屉查看 `id` 与 `rating` 属性。如果后续版本支持在画布上直接按属性字段显示标签、并支持按 `rating` 正负值自动区分红/绿边色，风险图谱的可读性会更上一层楼。

3. **对区块链与社交网络分析的课程收获**
   - 区块链交易网络、去中心化信任网络天然具有高度关联的图结构。本次实验让我真正体会到：**算法本身只是工具，结合业务语义解读图结构才是核心**——同样是 `cost = 2` 的最短路径，在 BitcoinOTC 里既可能是高信誉担保链，也可能是穿越头号恶意节点的欺诈预警链。将图算法（`algo.*`）与领域风控规则（方向性、正负符号、瓶颈阈值）相结合，才是图数据科学落地金融与区块链场景的关键。

---

## 四、项目文件结构

```text
tugraph-lab2/
├── README.md                                  # 实验二完整报告（本文件）
├── queries.cypher                             # 全套可直接复现的 TuGraph Cypher 脚本
└── images/
    ├── 01_computenest_deployed.png            # 阿里云计算巢 TuGraph 实例部署截图（敏感信息已脱敏）
    ├── 02_count_verification.png              # 5,881 点 / 35,592 边全量导入核验截图
    ├── 03_algo_shortestPath_2642_2898.png     # algo.shortestPath(2642, 2898) 运行截图
    ├── 04_algo_allShortestPaths_2642_2898.png # algo.allShortestPaths(2642, 2898) 运行截图
    ├── 05_risk_table_2642_2898.png            # 2642 → 2898 四条有向路径风险评分明细截图
    ├── 06_graph_visual_2642_2898.png          # 2642 → 2898 TuGraph「点边视图」图谱可视化截图
    └── 07_scammer_path_2642_493.png           # 2642 → 493 暴露恶意节点 3744 的路径对照截图
```
