# DSH Web Portable Intranet

在 Linux x86_64 环境中部署 DSH Web 的内网版。不创建 Cloudflare 隧道或临时公网 URL，通过云平台的端口预览访问。

## 前置条件

- Linux x86_64
- Bash、Node.js 22、npm 和 curl
- 可访问 npm registry 的网络
- 用于长期运行时，仓库必须位于持久化磁盘
- 云平台支持预览本地 `3080` 端口

## 从 Git 仓库部署

```bash
git clone <repository-url>
cd dsh-web-portable-intranet
./deploy.sh noauth
```

若文件系统没有保留 Git 的可执行权限，使用：

```bash
chmod +x ./*.sh
./deploy.sh noauth
```

首次执行会完成以下工作：

1. 将 `@deepseek-ai/dsh` 安装到 `runtime/dsh`。
2. 启动 DSH Web（仅监听 `127.0.0.1:3081`）。
3. 启动网页入口（监听 `0.0.0.0:3080`，供云平台预览）。
4. 在终端输出访问方式；本版不创建任何公网隧道或公网 URL。

部署脚本会等待服务健康检查通过；失败时查看 `logs/dsh.log` 或 `logs/proxy.log`。

## 访问模式

```bash
./deploy.sh noauth  # 免密公开访问，默认
./deploy.sh auth    # 带 Basic Auth 密码访问，可选
```

首次选择和后续切换会写入 `.dsh-auth-mode`。通过 MonkeyCode 使用时，从右上角「预览」选择 `3080` 端口访问。

## 日常操作

```bash
./status.sh  # 查看服务状态、访问方式和密码
./stop.sh    # 停止 DSH 和网页入口
./deploy.sh  # 重新启动；沿用已选择的访问模式
```

升级 DSH：

```bash
npm install --prefix runtime/dsh --registry=https://registry.npmmirror.com @deepseek-ai/dsh@latest
./stop.sh && ./deploy.sh
```

## 持久化与备份

以下文件会在首次运行后生成，且均已被 Git 忽略：

- `dsh-data/`：DSH 的会话、配置和凭据
- `runtime/`：本地安装的 DSH npm 依赖
- `.runtime/`：运行 PID 和模式状态
- `logs/`：服务日志
- `.dsh-web-password` 与 `.dsh-auth-mode`：访问密码和访问模式

这些内容不会随 `git push` 上传。需要迁移时，在项目目录执行：

```bash
tar -czf dsh-data-backup.tar.gz dsh-data runtime .runtime .dsh-web-password .dsh-auth-mode
```

恢复到另一台机器时，先 clone 本仓库，再在项目根目录解压该备份，最后执行 `./deploy.sh`。

## 安全说明

本版不运行隧道程序，也不生成公网 URL。DSH 仅监听本机回环地址，但网页入口为支持云平台预览而监听 `0.0.0.0:3080`；部署到非隔离环境时，应通过防火墙或安全组限制该端口的访问来源。不要把 `dsh-data/`、`.dsh-web-password` 或备份压缩包提交到公开仓库。

## 免责声明

本项目仅用于合法授权的部署、学习与测试。使用者须自行确认其使用方式、部署环境、数据处理及对外访问符合适用法律、平台规则和第三方服务条款；因使用本项目导致的服务中断、数据丢失、凭据泄露、网络访问或其他风险均由使用者自行承担。项目作者和贡献者不对任何直接或间接损失承担责任。
