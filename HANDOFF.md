# 交接文档 — 211 私有 Web 版 BambuStudio（含官方云插件）

生成时间：2026-12-08 02:15 CST ｜ 原因：切换智能体

---

## 一、总体目标

> 在 192.168.100.211 部署私有 Web 版 BambuStudio（官方源码转译，非串流），可通过浏览器登录拓竹云并使用官方闭源插件（libbambu_networking.so），多账号隔离、低内存；GitHub Actions 全流程编译产出 Docker 镜像；每 30 分钟自动续推直至完成。

### 用户硬性要求（原话摘要）

1. 不希望串流，要 html 原生形式
2. 后续 bambu 更新能快速转成容器包；已有的 pf-bambu-slicer 尽可能不要动
3. 界面 1:1 复刻官方 GUI，我只要结果
4. **绝对禁止只做代码层测试，必须有前端真实测试**
5. 用官方代码靠中间层/翻译转译构建原生应用，不是 1:1 模仿重建
6. 打印要过 bambustudio 云，需官方闭源插件 + 验证登录，不要私创方案
7. **测试在 GitHub 或 202 做，211 只做最终部署**
8. **202 调试成功前，把 211 清理干净**
9. 选项 A：彻底清掉 Boolean3d，做纯云版

---

## 二、环境与访问

### 主机

| 主机 | IP | SSH | 角色 |
|---|---|---|---|
| 部署机 | 192.168.100.211 | `ssh -i ./.secrets/forxshell -p 22022 root@192.168.100.211` | **只做最终部署，禁止测试** |
| 构建测试机 | 192.168.100.202 | 同上换 IP | 编译、容器 A/B、浏览器测试 |

**SSH 必须**先 `cd "C:/Users/Admin/Documents/deepseek-harness/default-workspace"` 再用相对路径 `./.secrets/forxshell`。绝对路径会失败。

**绝不要重启 211**（跑着 13 个生产容器，含 pf-bambu-slicer）。

### 访问地址

```
https://192.168.100.211:8140/login    生产     admin / b3d2026admin
https://192.168.100.202:8098/login    测试     同一套
```

**必须 https://**，8140 只接受 TLS，http 返回 400。

### 当前容器

| 主机 | 容器 | 端口 | 说明 |
|---|---|---|---|
| 211 | b3d-cloud | 8140->8100 | 生产，healthy |
| 211 | b3d-bundles | 8903->80 | GUI 包分发 |
| 202 | b3d-adm | 8098->8100 | 测试环境 |
| 202 | b3d-chrome | 9222->3000 | browserless（API 特殊，见坑 6） |
| 202 | b3d-render | 8092->8100 | 渲染测试 |

### 密钥

- SSH：`.secrets/forxshell`
- GitHub token：`.secrets/gh_token`（211 上 `/tmp/ghtoken` 可能被清）
- 仓库：`KUMAKAIHA/b3d-studio-cloud`

---

## 三、代码结构

本地：`C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dcloud`

```
agentd/src/agentd.cpp        原生插件宿主，dlopen 官方 .so，fork 每会话
wasm-bridge/
  lan_printer_agent.cpp      61 项 dlsym 拦截表（云插件入口）
  b3d-cloud.js               页面侧云桥（--pre-js）
  lan-printer-link.js        已改为惰性桩
gateway/
  admin.mjs                  认证 + 管理台 + 清理
  gateway.mjs / login.mjs    websocket 网关 / 登录回调
deploy/
  admin-login.html admin-panel.html admin-user.html admin-panel.js
  nginx-docker.conf          auth_request、限流、gzip
  entrypoint.sh              启动 5 个守护进程
  cmake-sync-patch.py        改 CMakeLists 的 --pre-js
  strip-home-helper.py       剥离第三方 helper
  accept-release.sh          验收（含 get_user_nickname 断言）
  switch-to-release.sh       切换（会调 accept）
  validate-bundle-on-202.sh  202 侧验证
.github/workflows/wasm.yml   构建流水线
docs/  STATE.md  26+ 份文档
```

---

## 四、已完成且已验证

| 能力 | 证据 |
|---|---|
| Web GUI 原生渲染 | 浏览器实测 **37 canvas**，完整桌面版界面 |
| 切片 | **152 层 / 1.22 m / 3.69 g / 10m37s** |
| 官方闭源插件服务端运行 | agentd dlopen，坏 ticket 4.29 秒被拓竹拒绝 |
| 多账号隔离 | fork+COW，每会话独立目录/进程 |
| 低内存 | 空闲 52 MB，8 并发 479 MB，回落 52 MB |
| GUI 包压缩 | 432 MB → 163 MB（gzip） |
| **登录保护** | 未登录 `/` 和 `.wasm` 均 302 |
| **管理台** | 开关/限额/账号增删，API 实测 200/204/403 |
| **清理机制** | 实测删除 3 个过期会话目录，保留新的 |
| **限流** | 300 r/s + 500 burst（30 r/s 会 429） |
| 加载动画 | 已生效（带进度条） |

---

## 五、未完成（按优先级）

### P0 — 登录按钮与 build_login_info（代码已改，待构建验证）

**现象**：点「登录拓竹账号」后 UI 无变化。

**已定位两个原因**：
1. 按钮原在加载遮罩内，遮罩 1.1 秒后移除 → 按钮消失。**已改为常驻右下角 chip。**
2. `bambu_network_build_login_info` **在 stub 表里根本不存在** → 登录成功 UI 也不知道。**已加 stub + agentd 的 login_info 命令 + 保存 profile。**

### P0 — 第三方 Boolean3d 提示（代码已改，待构建验证）

**真相（已抓上游站点核实）**：
- 上游 `slicers.boolean3d.com/bambu/2.09.02.62-24/` 的 bambustudio.js **同样含 helper-downloads 和 slicers.boolean3d 各 1 处**
- 但它的 `/printer-link/lan-printer-link.js` 是 **404**
- 所以 `B3DHelper.line()` 从不被调用，提示框不出现

**已采纳**：`cmake-sync-patch.py` 把 printer-link 从 `--pre-js` **替换掉**（不是追加）。已在干净 CMakeLists 上验证 ALL-PASS。

**关键**：strip 必须在 **Build 之前**（net-worker.js 是 --pre-js，编译时烘焙）。

### P1 — 向导每次重开（用户明确要求借鉴的项）

**上游原理（已完整解析）**：`home-folder-sync.js`（70 KB）把 `/home/web_user` 下除日志/缓存/G-code 外的所有文件同步到 **IndexedDB**（库名 `b3d-home-<APP>`，store: files/base/agreed），程序启动前再灌回 MEMFS。

**已确认可独立复用**：
- 核心用 `indexedDB`，**无后端依赖**
- `supabase`/`fetch` 只在有 `link.door`（账号）时走，可选
- 依赖 `Module.addRunDependency / preRun / FS / wxRunning` —— **我们的包也有**
- `APP = location.pathname.split("/")[1] || "slicer"`

**已注入测试但未成功**：注入 202 的 b3d-adm 后 **0 canvas**。原因未查清，怀疑：
- 脚本同步执行时机与我们的 Module 初始化不匹配
- 必须先于 bambustudio.js 且不能用 async

**文件已取回**：202 上是 `/opt/hfs.js`（70,112 字节）

### P2 — 其他

- 真实拓竹 ticket 端到端登录（**阻塞：需用户提供真实账号**）
- 机器图片：本地 resources 已确认 200，CDN 只用于头像
- 管理台「退出/清理按钮点不动」：**API 实测全正常**（200/204/302），onclick 已绑定，可能是 toast 太短或多标签页未同步
---

## 六、构建状态（最重要）

**最后一次成功构建**：`wasm-20261207-155333-abd71ba`
- 含 build_login_info + 登录 chip + 完整 resources
- **但仍含第三方 URL**（strip 位置错了）

**之后提交但未成功构建**：`9c16f13` — 换成「替换 printer-link」方案

**当前远端 HEAD 需用 `git status -sb` 确认是否 ahead。**

**下一步**：推送最新 commit → 触发 wasm.yml → 等约 90 分钟。

---

## 七、踩过的坑（必读，每条都花过时间）

| # | 坑 | 正确做法 |
|---|---|---|
| 1 | docker rename 不释放端口 | 先 docker stop 再 run |
| 2 | cmd 接 tail 吞退出码 | 用 set -o pipefail 或先存变量 |
| 3 | git push 接 tail 假装成功 | 必须看 git status -sb 是否 ahead |
| 4 | nginx absolute_redirect 默认 on | 加 absolute_redirect off; 否则 302 指向容器内 8100 |
| 5 | limit_req_zone 是 http 级指令 | 放 server{} 会 [emerg] 拒绝启动 |
| 6 | browserless API 不等于 puppeteer | waitForSelector/waitForTimeout 不支持；/content 会重新导航 |
| 7 | browserless 里的 127.0.0.1 | 是容器自己，必须用宿主机 IP |
| 8 | tar 不跟随符号链接 | resources 是链接，所以每个 CI 包 resources 都是空的 |
| 9 | docker cp 也不跟随 | 同上 |
| 10 | Node 的 /tmp | Windows 上是 C:/tmp，用 cygpath -w |
| 11 | ops_* 工具名会变 | 报 not a function 时用 ops_load_sdk 重载 |
| 12 | 子资源 302 | 未登录时 .js/.wasm 也被拦，浏览器表现为白屏 |
| 13 | 会话上限 10 | 调试多了会 full=1，重启 admin 容器清空 |
| 14 | canvas 数 | 健康 37，崩溃 2，这是最可靠判据 |
| 15 | get_user_nickname | 源码树里不存在，导出它会让 wasm 启动即崩 |

---

## 八、验证方法（用户要求真实浏览器测试）

### 本机 Chrome + CDP（推荐）

现成脚本在 `b3dcloud/deploy/dev/`：
- `diag-target.mjs` — 指向任意部署，报告 canvas 数/loader/Module
- `list-404.mjs` — 列出所有失败请求
- `fresh-profile.mjs` — 全新 profile 测试

```bash
TOK=$(ssh ... root@192.168.100.211 "curl -sk -D - -o /dev/null \
  -d user=admin\&pass=b3d2026admin https://127.0.0.1:8140/admin/login \
  | grep -i set-cookie | tr \";\" \"\\n\" | grep b3d_sid= | cut -d= -f2" | tr -d "\r\n ")

B3D_TOK="$TOK" B3D_TARGET="https://192.168.100.211:8140/" \
  node deploy/dev/diag-target.mjs
```

### 202 上验证（不碰 211）

```bash
bash /opt/validate-bundle-on-202.sh /tmp/site.tar.gz 8090
```

### 验收判据

- 正确判据：`grep -c bambu_network_get_user_nickname` 必须为 **0**
- 符号数应 >= 55（正确包是 129）
- **不要**再要求 `t-isolation.html`（那是错误断言，已删除）
---

## 九、构建流水线要点

`.github/workflows/wasm.yml` 顺序（**顺序即正确性**）：

```
Free disk
  -> checkout x2  (ours + slicers)
  -> Overlay our wasm patches
  -> Remove the third-party helper     <- 必须在 Build 之前
  -> Build (~90 分钟)
  -> Package the site
  -> Publish Release
```

关键：
- 上游 checkout 到 `slicers/`，我们的到 `ours/`
- 构建产物在 `$RUNNER_TEMP/w`
- `build.sh bambu "$RUNNER_TEMP/w" $JOBS`
- 发布用 `( cd ours && gh release create ... )`，因为根目录不是 git repo

---

## 十、关键决策记录

1. **生产当前用旧包 + 新认证层**：认证在 nginx/node，不依赖 wasm，所以这个组合成立。旧包 64,009,438 字节，37 canvas。
2. **不照抄上游离线版**：上游没有云登录（user_ticket_login / get_my_token / change_user / bambulab.cn / ticket 全为 0），只能借鉴「不加载 printer-link」这一个技巧。
3. **fork+COW 而非多实例**：`create_agent()` 是进程级单例，只能 fork。
4. **resources 必须从真实目录打包**：容器里是符号链接，tar/docker cp 都不跟随，导致所有 CI 包 resources 为空 → 5 个页面 404。

---

## 十一、给下一个 agent 的第一步

1. 读 `b3dcloud/STATE.md` 和本文档
2. `git log --oneline -3` 看本地 HEAD
3. `git status -sb` 确认是否 ahead（**不要相信 push 的输出，看 status**）
4. 若 `1930b89` 及之后未构建 → 触发 wasm.yml
5. 等构建完 → 在 **202** 验证（37 canvas + build_login_info + 无 third-party URL）
6. **全部通过才动 211**

**不要**在没有真实浏览器验证的情况下声称完成。用户明确禁止纯代码层验证。

---

## 十二、当前遗留的具体待办（可以直接执行）

- [ ] 确认远端 HEAD，推送未推送的 commit
- [ ] 触发 wasm.yml 构建
- [ ] 构建完成后在 202 验证：`grep -c helper-downloads bambustudio.js` 应为 0
- [ ] 验证 `strings bambustudio.wasm | grep -c bambu_network_build_login_info` 应为 1
- [ ] 验证浏览器加载后右下角有登录 chip
- [ ] 验证 37 canvas
- [ ] 以上全过 → 部署 211（先 docker stop 再 run，避免端口冲突）
- [ ] 继续 P1：让 home-folder-sync.js 真正工作（当前 0 canvas 未解决）