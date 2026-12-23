# RouteKit Agent 协作规范

## 文档权威顺序

`blueprint.md` > `DESIGN.md` > `dev-landing.md` > `plan-*.md` > 代码。

产品语义、状态机与业务规则以 `blueprint.md` 为准；视觉 Token 与状态徽章以 `DESIGN.md` 为准；工程落地以 `dev-landing.md` 为准。领域术语必须使用 `GLOSSARY.md` 中的规范名称。架构决策见 `docs/adr/`。

## 模块边界铁律

- `RouteKitDomain`：纯领域，仅依赖 Foundation，禁止 IO / 进程 / UI。
- `RouteKitStorage` 与 `RouteKitSystem` 彼此不可见。
- `RouteKitApp` 仅依赖 `RouteKitCore` 与 `RouteKitDomain`，禁止直接依赖 Storage / System，禁止裸 `Process`、`NSAppleScript`、`FileManager` 文件直写。
- 所有系统写入必须经过 `RouteApplyCoordinator`，禁止绕过 Preflight 与快照直接调用 `PrivilegeExecutor`。
- 解析器 Fail-Closed：解析失败严禁降级为空列表。

## 验证入口

所有本地自测与 PR 必须通过：

```bash
./scripts/check.sh
```

自动化测试全程使用 Stub，零 sudo、零管理员弹窗、不改本机真实网络配置。

## Agent skills

### Issue tracker

Issues live as local markdown files under `.scratch/<feature>/`. See `docs/agents/issue-tracker.md`.

### Triage labels

The five canonical triage roles use their default label strings. See `docs/agents/triage-labels.md`.

### Domain docs

single-context. See `docs/agents/domain.md`.
