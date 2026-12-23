---
status: accepted
---

# M0 技术尖刺 S1–S5 结论

采集环境：macOS 26.6.2，Swift 6.4.2，单服务 `Ethernet (en0)`。只读命令均注入 `LC_ALL=C`。

## S1 只读 networksetup

- 空永久路由实机文案为 `There are no additional IPv4 routes on <service>.`，与早期落地文档中的历史句式不同。解析器同时接受两种已知空态文案，其余 Fail-Closed。
- 非法服务名退出码 4，输出 `is not a recognized network service.`
- 本机无停用服务与中文服务名；对应样本按实机格式合成并入库。
- 黄金样本中的本机内网地址已脱敏为 `10.0.10.0/29`。

## S2 提权写入

未执行。见 ADR-0004 与 `docs/implementation-decisions.md` D3。

## S3 netstat / route get

- 实机 `netstat -rn -f inet` 出现 BSD 简写 `10.0.10/29`（脱敏后）、`127`、`169.254`。
- `route -n get` 可解析 default 与 loopback；本机对测试地址通常命中 default，而不是 `not in table`。
- 合成夹具覆盖 `172.18`、`10.196.150` 与 `utun4`。

## S4 纯 CLT 打包

使用 `scripts/package-app.sh`、`sips`、`iconutil` 组装 `RouteKit.app`，不依赖 `.xcassets`。本机已生成 ad-hoc 签名包并以 `--stub` 启动进程，确认 Bundle 标识为 `dev.routekit.app`、图标 `.icns` 存在。关窗拦截与菜单栏动态切换未做完整 GUI 点击验收。

## S5 离线扩展坞写入

未执行真机拔插与提权写入。离线校验以系统永久配置为准的语义由 Stub 协调器测试覆盖。
