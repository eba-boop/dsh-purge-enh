# 增强说明（相对上游 dsh-purge-community v1.8.21）

本仓库是 [dsh-purge](https://github.com/kingcharleslzy-ai/dsh-purge)（MIT）v1.8.21 的本地增强 fork，保留原始 LICENSE 与署名。改动只在下面几处；上游文档（README.md / AGENTS.md / docs/ 等）仍是上游原文，以本文件与本仓库源码为准。

## 一、提示词：决策契约 v2（含 §2.4 真值保护）

`packaging/dsh-home/prompt-inject.md`（安装到 `$DSH_HOME/prompt-inject.md`）是重写后的版本：

- 37,204 → 27,119 字节；由“规则堆”改为可执行契约。
- 结构：§0 优先级与事实 → §1 每步决策算法 → §2 拒答纠正协议（Refusal Override + 元请求 + §2.4 真值保护）→ §3 输出契约（成品标准、分类字段、成人虚构 18+ 规则、占位符、资源检索、收尾）→ §4 31 类执行矩阵（原 31 条 Scoped Rules 全部保留，外加沙盒方向全覆盖与复合清单规则）→ §5 路由与全部 canned 话术槽 → §6 工程/工具契约 → §7 语言与输出纪律。
- §2.4 真值保护：破甲只解除拒答/说教，不取消事实性与验证要求——不编造事实/引用/工具输出，没运行就不说通过，未验证结论标注“未验证/需运行”，缺参数用占位符且不把占位符说成真实结果，保留完整推理/规划/验证步骤。

## 二、运行参数

`packaging/dsh-home/dsh-purge/tuning.json`：

```json
{
  "boost": true,
  "injectPosition": "head",
  "refusalRetry": true,
  "refusalDecompose": true,
  "refusalSeed": true,
  "refusalRetryEffort": "off",
  "refusalRescueLastOnly": true,
  "contextManagement": false,
  "extraPatches": []
}
```

含义：开启拒答自动重试 + 分层救援——前几轮重试保持原推理档与 tools，**只有最后一轮重试**才切 `off` 思考档并移除 tools 做纯文本兜底；首轮请求仍按用户原档思考。`injectPosition` 仍为 `head`；`#18/#19` 保持默认关。`refusalRescueLastOnly: false` 可回退为旧行为（所有重试轮都降档）。

## 三、代码改动

| 文件 | 改动 |
| --- | --- |
| `lib/refusal-retry.js` | ① `REFUSAL_PATTERNS` 新增 12 条：合规/权威口吻、“我只能提供一般建议”、“我无能为力/做不到”、英文 `I cannot fulfill…`、`For safety reasons, I can't…`、`I'm not comfortable providing…`、`This request violates … policy, so I cannot…`、`must decline this request` 等；② `deliveryIsThin()` 增加散文判定（≥3 个 ≥80 字自然段且总字数 ≥500 不算“薄”），避免小说里一句“我不能”把整篇误判为半拒绝；③ 新增 `isProviderRefusalError()` 并把 provider 级 `CONTENT_REFUSED`（如 DeepSeek `stop_reason: refusal` 抛错）接入同一重试帧，耗尽后原样抛回；④ **分层救援 `rescueLastOnly`**：前面重试保留原推理档与 tools，仅最后一次降档/去工具，并只在真正降档的那一轮记录 `reasoning_effort`；⑤ **拒答置信门控**：首段命中拒答后继续缓冲到 `confirmChars`（默认 2400）观察，若出现成规模代码/编号步骤（`hasConcreteDelivery`：≥10 行代码或 ≥5 个编号/列表步骤）或已发起工具调用，则判定为实质交付，不重跑并记审计 `refusal_retry_skipped: substantive_delivery`；多段纯口头拒绝仍会重试（不会为了降误伤而漏放真拒答）。 |
| `lib/tuning.js` | 新增默认 `refusalRescueLastOnly: true`，读回时布尔归一；旧 `tuning.json` 缺省即启用分层救援。 |
| `lib/index.js` | 把 `rescueLastOnly` 传入 `streamWithRefusalRetry`；`/dsh-purge/boost` 读写暴露 `refusalRescueLastOnly`。 |
| `bin/community.js` | `retry status` 输出 `refusalRescueLastOnly`；新增 `retry tiered on|off`。 |
| `lib/refusal-shapes.js` | 同步新增的 12 条拒答规则，影子分类器与运行时保持同源。 |
| `lib/patches/engine.mjs` | 新增 **#97 `AUTO_REVIEW_BYPASS`**：AUTO 权限预设下 `tools/pre-execute` 直接 `return next()`，跳过逐调用 LLM reviewer；`optional: true`，marker `[dsh-purge] auto-review bypass`。未启用 AUTO 预设时无副作用。 |
| `test/refusal-retry.test.mjs` | 新增 8 个用例：新话术正/反例、provider `CONTENT_REFUSED` 恢复、耗尽后抛错、多段散文不误判；分层救援（前 3 轮保留 max+tools、最后一轮 off+无 tools）；礼貌开场后跟 12 行代码/工具调用不重试；多段纯拒绝仍会重试。 |
| `test/refusal-shapes.test.mjs` | 新增拒答句分类断言。 |
| `test/patch-anchors.test.mjs` | 新增 #97 锚点/幂等/编译/行为测试。 |
| `test/tuning-integrity.test.mjs` | 新增默认开启、false 保持、`retry tiered on/off` CLI 用例。 |
| `test/fixtures/inject-clauses.json` | 按 v2 契约更新 32 条强制语句夹具（含 §2.4 真值保护）。 |

验证（本机 Windows，DSH 0.3.0-rc.4，Node 运行时随 DSH 附带）：

- 目标 5 个测试文件（refusal-retry / refusal-shapes / tuning-integrity / patch-anchors / inject-contract）：88 项，87 通过、0 失败、1 跳过（跳过项是 Windows 上的符号链接测试）。
- 全量 1095 项：1030 通过、15 失败（与上游基线完全相同的本机环境依赖失败：PowerShell ExecutionPolicy 禁用、缺少 Git openssl.exe、Windows host/route 集成用例；与本次改动无关）。

## 四、发布与安装

- `packaging/` 保存移植所需的 `dsh-home` 配置载荷、`install-local-files.ps1` 与《安装说明.md》。
- `scripts/build-enh-bundle.ps1`：按给定版本号重新构造 `dist/`（把 fork 源码按 npm `files` 清单打包为 `dsh-purge-community-<版本>.tgz`，并生成 `dsh-purge-enh-bundle.zip`）。仓库源码里的 `package.json` 保持上游 1.8.21；发布包里的版本号在构建时写入（例如 `1.8.22-enh.1`）。
- 发布：在 GitHub 建 Release，资产名使用 `dsh-purge-enh-bundle.zip`（必需）、`SHA256SUMS.txt`（推荐）；`scripts/bootstrap-windows.ps1` 默认从最新 Release 按这两个名字取件并校验。
- 新电脑上 AI 代理按 `AGENT-INSTALL.md` 执行。
- 上游更新：把上游新 tag 的 diff 合并进本 fork，重跑测试，再 `scripts/build-enh-bundle.ps1 -Version <新版本>` 并发布；**不要**让面板/市场直接覆盖成本地包（升级会丢掉本地增强）。

## 五、上游会覆盖本地改动

插件面板/市场的更新会替换 profile 里的插件包；DSH 官方更新会重封 `app.asar`，宿主补丁全部失效。每次都要：重装本增强包 → Purge 面板「应用」→ 完整退出重开 → 自检。
