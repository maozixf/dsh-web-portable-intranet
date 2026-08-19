DSH Web 一键部署包（无公网版，Linux x86_64 / Node.js 22）
适配魔搭云机、MonkeyCode 云机等无公网端口环境
【本版强调：无公网暴露、无隧道转发】
本版不建立任何公网隧道（无 cloudflared、无 trycloudflare 公网地址），服务只监听在云机内部：
- DSH Web 只监听 127.0.0.1:3081（仅本机回环，云机外部不可达）
- 网页入口只监听 0.0.0.0:3080，但只能通过云平台自带预览访问（MonkeyCode 右上角「预览」→ 3080）
- 不向公网开放任何端口、不转发任何流量到公网

【一、重要：必须解压在持久盘】

魔搭/其他云机回收容器时会清空系统盘（/usr/local、/root），只有放在持久目录里的数据才能保留：
- 魔搭：默认持久盘 /mnt/workspace
- MonkeyCode：默认工作目录 /workspace

本包的全部内容（dsh 程序、会话历史、配置、凭据）都保存在解压目录内，
所以务必把压缩包上传并解压到上述持久目录（上传后终端一般就在该目录）。
容器回收后，解压目录里的内容全部还在，重新运行一次即可零下载恢复。

【二、安装部署】

1. 把 dsh-web-portable-intranet.tar.gz 上传到云机持久盘目录（上传后终端一般就在该目录）。

2. 解压并运行（在压缩包所在目录执行，无需改任何路径）：

   tar -xzf dsh-web-portable-intranet.tar.gz && chmod +x dsh-web-portable-intranet/*.sh && dsh-web-portable-intranet/deploy.sh

3. 如果不知道压缩包在哪，用下面这一行自动定位并解压运行：

   F=$(find / -name dsh-web-portable-intranet.tar.gz 2>/dev/null | head -1); D=$(dirname "$F"); tar -xzf "$F" -C "$D" && chmod +x "$D/dsh-web-portable-intranet"/*.sh && "$D/dsh-web-portable-intranet/deploy.sh"

【三、首次运行会自动完成】

1. 把 dsh 程序安装到本目录 runtime/dsh（npm --prefix 安装到持久盘，不装系统盘；首次需联网下载，之后回收无需再下）
2. 把 dsh 数据目录（DSH_HOME）设为本目录 dsh-data，会话历史/配置/凭据全部保存在这里；
   若检测到系统盘有旧数据（/root/.dsh），会自动整体迁移过来，历史会话不丢
3. 启动 DSH Web（127.0.0.1:3081，仅内网）
4. 启动网页入口（0.0.0.0:3080），默认免密模式，也可选择带密（见【四】）

【四、访问模式：免密（默认）/ 带密】

首次部署时会询问选择，直接回车 = 免密。选择会保存到本目录 .dsh-auth-mode，容器回收后自动沿用。

- 免密模式：无需登录，浏览器打开地址即可访问（任何人拿到地址都能访问）
- 带密模式：访问需用户名 dsh + 密码（密码保存在本目录 .dsh-web-password）

之后想切换模式，直接重新部署即可（会自动重启网页入口，服务中断约 1 秒）：
- 切到带密：./deploy.sh auth
- 切回免密：./deploy.sh noauth

部署完成后，终端会统一显示一次访问信息卡：
- 🖥️ MonkeyCode 地址：右上角「预览」→ 3080
- 免密模式：浏览器打开即可；带密模式：用户名 dsh + 信息卡上的密码（无需在云平台开放端口）

【五、容器回收后恢复】

魔搭容器回收后，持久盘 /mnt/workspace 上的本目录完整保留；
MonkeyCode 删除容器后，默认工作目录 /workspace 数据不丢失。
重新打开云机后，进入本目录执行一次：

   ./deploy.sh

即可完全恢复：dsh 程序直接复用（runtime/dsh）、会话/配置/凭据直接恢复（dsh-data），全程零下载。

【六、常用操作】（在解压出的 dsh-web-portable-intranet 目录内执行）

- 查看状态/访问方式：./status.sh
- 停止全部服务：./stop.sh
- 重新部署（容器重启/回收后）：./deploy.sh

【七、升级 DSH 到最新版】（云机上执行）

   npm install --prefix runtime/dsh --registry=https://registry.npmmirror.com @deepseek-ai/dsh@latest
   然后重启：./stop.sh && ./deploy.sh

【八、手动备份数据】（可选，把会话/配置打包成 dsh-data-backup.tar.gz）

   tar -czf dsh-data-backup.tar.gz dsh-data .dsh-web-password .dsh-auth-mode

【九、注意事项】

1. 云机必须能访问外网（npm），仅首次部署需要下载。
2. 本版强调【无公网暴露、无隧道转发】：不建立任何公网隧道（无 cloudflared、无公网地址），
   只能用云平台预览访问（MonkeyCode 右上角「预览」→ 3080）；如确需公网地址，请使用带 cloudflared 的完整版。
3. 默认免密（无密码验证），任何人拿到地址即可访问；如需带密，执行 ./deploy.sh auth，
   密码保存在本目录 .dsh-web-password；切回免密执行 ./deploy.sh noauth。
4. 会话历史/配置/凭据保存在 dsh-data，回收后保留；首次部署时自动从 /root/.dsh 迁移旧数据。
5. 网页入口默认免密（Basic Auth 关闭），带密模式才启用 Basic Auth；DSH 内部服务只监听 127.0.0.1:3081。
6. npm 下载默认走国内镜像 registry.npmmirror.com。
7. 前提：云机系统镜像自带 Node.js 22（node/npm），本包不携带 node。
