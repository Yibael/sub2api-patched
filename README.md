# sub2api-patched

在官方 [sub2api](https://github.com/Wei-Shaw/sub2api) 发布版上应用补丁。自 v0.2.32-p1 起计划同时提供 linux/amd64 镜像和同一构建的后台更新包。**发布 ≠ 部署**；旧版 0.2.30 需要先通过 Compose 换一次镜像。

## 现在的补丁

| 补丁 | 作用 | 来源 |
| --- | --- | --- |
| `0001-forward-claude-code-agent-id-headers.patch` | 转发 Claude Code 子 agent 的 `x-claude-code-agent-id` / `x-claude-code-parent-agent-id` 请求头 | [Wei-Shaw/sub2api#7931](https://github.com/Wei-Shaw/sub2api/pull/7931)，作者 Cd1s |
| `0002-images-multipart-avoid-extra-copies.patch` | `/v1/images/edits` 等 multipart 请求不再多存两份上传图片：解析出的图片引用请求体；OpenAI API key 账号在模型名不变时直接转发原始请求体 | 自写，官方暂无对应 issue / PR |
| `0003-sineroute-account-quality.patch` | SineRoute 账号质量查询 | 自有接口 |
| `0004-patched-online-update.patch` | 自有更新源、补丁版本比较、强制校验、移除官方手工回滚指令 | 基于 v0.2.32，含单测 |

为什么需要 0002：编辑请求在等上游的整段时间里，内存中存着请求体、解析时复制的图片、为改模型名重新拼的请求体共 3 份，请求体内存预算只计 1 份。200 个 2.77MB 的编辑同时在途时，sub2api 超出 GOMEMLIMIT 约 500MB，4GB 主机可用内存只剩约 270MB。打补丁后每个请求常驻从请求体 +6.98MB 降到 +0.01MB。

为什么需要 0001：sub2api 只转发白名单（`backend/internal/service/gateway_service.go` 的 `allowedHeaders`）里的请求头，Claude Code 的头只放行了 `x-claude-code-session-id`。子 agent 的请求和主会话共用这个会话 ID，只能靠 agent ID 区分；ID 被丢掉后，下游的 CLIProxyAPI（以及 cred-guard 插件）把所有子 agent 都算进主会话，挤在同一个上游账号上。

## 构建和发布

- 现有 Actions 每小时检查上游稳定版。新版本默认 p1；同一版本改补丁，手动运行 build，填上游 tag（如 `v0.2.32`）和更大的 revision（如 `2`）。手动运行默认只验证，勾选 publish 才发布，仅允许 main。已发布或比已发布版本旧的组合跳过。历史 `built-versions.txt` 仅供查阅。
- 从同一个镜像提取 `/app/sub2api`，发布 `sub2api_0.2.32-p1_linux_amd64.tar.gz` 和 `checksums.txt`，对应 GitHub Release `v0.2.32-p1`、GHCR 标签 `0.2.32-p1`。发布前跑 Go 定向测试和 Docker 启动/重建检查。勿复用已发布版本；构建失败时先检查草稿、标签和 GHCR 状态。镜像推送与 Release 非原子操作。
- 在线更新、历史回滚均固定到公开的 `Yibael/sub2api-patched`，仅接受该 tag 的精确文件路径。SHA256 检测传输损坏，不是独立签名。保护 main、Actions 和发布权限，禁止不受信任的代码取得发布令牌。更换仓库须同步修改补丁及 workflow。
- 合并前先在开发分支手动执行不发布的构建（若默认分支尚无新输入，先在隔离环境测试）。合并到 main 后已有定时任务可能发布下一版并更新 `:latest`；生产请固定版本并关闭任何自动换镜像工具。不要把发布当成上线许可。

## 首次接入（先在隔离环境）

以下用示例版本，先确认它已经发布。备份 PostgreSQL、配置和数据卷，检查迁移兼容性，再安排首次换容器窗口。把 [覆盖文件](docker/compose.patched.yaml) 放到原 compose 文件旁。确认服务名是 sub2api，保留原有配置、网络与数据挂载。在该目录的 .env 固定 `PATCHED_IMAGE_VERSION=0.2.32-p1`。每次 Compose 操作都带上同一份覆盖文件和同一项目名。

```sh
docker compose -f docker-compose.yml -f compose.patched.yaml config -q
docker compose -f docker-compose.yml -f compose.patched.yaml pull sub2api
docker compose -f docker-compose.yml -f compose.patched.yaml up -d --no-deps sub2api
```

- 默认不加覆盖文件：`image` 模式，只运行镜像原件，勿点在线更新。覆盖文件启用 `persistent`，首次将程序写入独立的 `/app/bin` 命名卷，后续以卷内版本为准，重建或换镜像不会自动覆盖。程序始终以非 root 用户运行。每个实例独占一个程序卷；不要挂载整个 /app、单个可执行文件或 Docker socket，不要覆盖默认 entrypoint。
- 后台检查版本，人工确认后更新并点击重启，检查实际版本、日志、旧请求排空和计费。仅对兼容的 Worker 版本使用热更新；保留默认 Supervisor，确认内存容得下两个 Worker。探针通过不代表数据库和长请求一定兼容。
- 若需回退，先确认数据库可降级。后台可选近三个较旧发布版。启动失败、卷损坏、更新 Supervisor 或基础依赖时，在 .env 中设置 `SUB2API_PATCHED_MODE=image` 并固定已知可用镜像，重新执行上述命令；这会绕过旧卷，不会删除它。恢复持久模式前先检查卷内版本，必要时换一个全新命名卷，从正确镜像重新初始化。不要用 `down -v`。
- 验收至少覆盖 p1 → p2、长 SSE / WebSocket 与生图、数据库迁移、失败回滚、重建后版本保持，以及恢复上一镜像。不要在生产直接试验。

## 维护

用 `scripts/apply-patches.sh <干净的上游源码目录>` 验证补丁；冲突时停止构建。镜像启动测试：`bash scripts/test-image.sh ghcr.io/yibael/sub2api:0.2.32-p1 0.2.32-p1`（在 amd64 测试机运行，创建并清理独立测试卷）。上游 LGPL-3.0；保留上游源码版本、补丁、构建方式与许可。
