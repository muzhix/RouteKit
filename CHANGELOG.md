# Changelog

## Unreleased

- 主界面侧边栏左下角显示当前应用营销版本，版本号来自 Info.plist / `AppVersion`
- M0：工程骨架、解析器黄金样本、`./scripts/check.sh` 与 CI
- M1：拓扑 / 永久路由 / 内核表只读闭环与安全写入管线
- M2：三态对账、漂移拦截、互斥切换与 JSON 导入导出
- M3：路由诊断、Fake-IP、探测与可选菜单栏
- M4：快照回滚、部分失败隔离与本地 ad-hoc 打包
- 验收补齐：损坏配置双恢复动作、关窗三态确认、待应用差异预览、导入差异预览、快照对比、孤儿批量重绑、内核表筛选
- 品牌图标替换为浅色 / 深色成套资源；设置支持浅色、深色、跟随系统，默认跟随系统
- Release 打包生成可拖放到「应用程序」的安装 DMG，并由 tag workflow 发布到 GitHub Release
- 平台版本号收口到仓库根目录 `VERSION`，可用 `./scripts/bump-version.sh` 一键同步 DMG 文件名、`Info.plist` 与导出 `appVersion`
- 设置支持中文 / English 切换，未选择时默认英文，选择写入本地偏好
