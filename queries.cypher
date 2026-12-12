// ============================================================================
// 区块链与数字货币 · 实验二（作业 2）
// 主题：基于路径查找算法的比特币场外交易（BitcoinOTC）信任背书链追踪与风险路径甄别
// 平台：TuGraph v4.5.2（阿里云计算巢）
// 图项目：bitcoinotc（5,881 节点，35,592 条有向带权信任边）
// ============================================================================

// ----------------------------
// 0. Schema 建模（DDL）
// ----------------------------
CALL db.createVertexLabel('user', 'id', 'id', 'INT32', false);
CALL db.createEdgeLabel('rate', '[]', 'rating', 'INT32', false, 'time', 'INT64', false);

// 导入 user.csv (5881 条) 与 rate.csv (35592 条) 后核验点边总数
MATCH (n:user)
WITH count(n) AS vertex_count
MATCH ()-[r:rate]->()
RETURN vertex_count, count(r) AS edge_count;

// 查看 TuGraph 运行版本信息
CALL dbms.system.info();


// ----------------------------
// 1. 全网核心高信誉节点与高风险节点画像（定位分析锚点）
// ----------------------------
// 1.1 累计获评总分 Top 5 核心高信誉交易员
MATCH ()-[r:rate]->(u:user)
RETURN u.id AS user_id, count(r) AS in_degree, sum(r.rating) AS total_rating
ORDER BY total_rating DESC
LIMIT 5;

// 1.2 获负评次数 Top 5 高风险交易员
MATCH ()-[r:rate]->(u:user)
WHERE r.rating < 0
RETURN u.id AS user_id, count(r) AS neg_count, sum(r.rating) AS neg_rating_sum
ORDER BY neg_count DESC
LIMIT 5;


// ----------------------------
// 2. 实验二：单一最短路径查找（algo.shortestPath）—— 2642 -> 2898
// ----------------------------
MATCH (x:user {id: 2642}), (y:user {id: 2898})
WITH x, y
CALL algo.shortestPath(x, y)
YIELD nodeCount, totalCost, path
RETURN nodeCount, totalCost, path;


// ----------------------------
// 3. 实验三（场景 A）：全量最短路径查找与风险明细拆解 —— 2642 -> 2898
// ----------------------------
// 3.1 TuGraph 内置全量最短路径算法
MATCH (x:user {id: 2642}), (y:user {id: 2898})
WITH x, y
CALL algo.allShortestPaths(x, y)
YIELD nodeIds, relationshipIds, cost
RETURN nodeIds, relationshipIds, cost;

// 3.2 有向 2 跳信任路径评分明细（揭露 4 条路径中 3 条为负评预警）
MATCH (x:user {id: 2642})-[r1:rate]->(m:user)-[r2:rate]->(y:user {id: 2898})
RETURN x.id AS src, m.id AS mid, y.id AS dst,
       r1.rating AS r1_rating, r2.rating AS r2_rating,
       (r1.rating + r2.rating) AS total_rating
ORDER BY r2_rating DESC;

// 3.3 2 跳路径子图可视化（在「点边视图」查看）
MATCH p=(x:user {id: 2642})-[r1:rate]->(m:user)-[r2:rate]->(y:user {id: 2898})
RETURN p;


// ----------------------------
// 4. 实验三（场景 B）：全量最短路径中识别头号恶意节点穿越 —— 2642 -> 493
// ----------------------------
// 4.1 TuGraph 内置全量最短路径算法
MATCH (x:user {id: 2642}), (y:user {id: 493})
WITH x, y
CALL algo.allShortestPaths(x, y)
YIELD nodeIds, relationshipIds, cost
RETURN nodeIds, relationshipIds, cost;

// 4.2 有向 2 跳评分明细（暴露穿过全网差评第一节点 3744 的 -10/+10 伪信任链）
MATCH (x:user {id: 2642})-[r1:rate]->(m:user)-[r2:rate]->(y:user {id: 493})
RETURN x.id AS src, m.id AS mid, y.id AS dst,
       r1.rating AS r1_rating, r2.rating AS r2_rating,
       (r1.rating + r2.rating) AS total_rating
ORDER BY r1_rating ASC;


// ----------------------------
// 5. 实验四：3 跳远程信任传导与纯正向高信任路径过滤 —— 7 -> 760
// ----------------------------
// 5.1 TuGraph 内置全量最短路径算法（确定最短跳数 cost = 3）
MATCH (x:user {id: 7}), (y:user {id: 760})
WITH x, y
CALL algo.allShortestPaths(x, y)
YIELD nodeIds, relationshipIds, cost
RETURN nodeIds, relationshipIds, cost;

// 5.2 有向 3 跳全部最短路径明细（含 1 条末端 -5 风险路径）
MATCH (x:user {id: 7})-[r1:rate]->(m1:user)-[r2:rate]->(m2:user)-[r3:rate]->(y:user {id: 760})
RETURN x.id AS src, m1.id AS hop1, m2.id AS hop2, y.id AS dst,
       r1.rating AS r1, r2.rating AS r2, r3.rating AS r3,
       (r1.rating + r2.rating + r3.rating) AS sum_rating
ORDER BY sum_rating DESC;

// 5.3 引入全链路正向瓶颈约束，过滤负评路径并按综合信任度排序
MATCH (x:user {id: 7})-[r1:rate]->(m1:user)-[r2:rate]->(m2:user)-[r3:rate]->(y:user {id: 760})
WHERE r1.rating > 0 AND r2.rating > 0 AND r3.rating > 0
RETURN x.id AS src, m1.id AS hop1, m2.id AS hop2, y.id AS dst,
       r1.rating AS r1, r2.rating AS r2, r3.rating AS r3,
       (r1.rating + r2.rating + r3.rating) AS sum_rating
ORDER BY sum_rating DESC;
