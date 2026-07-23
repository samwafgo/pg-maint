# pg-maint

**PostgreSQL 绿色版多版本维护工具（Windows / 单个 bat）**

[English](README.md) · 中文

一个不到 25 KB 的批处理脚本，把 Windows 上「绿色版 PostgreSQL」的**版本识别、端口查看、运行状态、安装、启动、停止、卸载**全部收进一个菜单。不需要安装任何运行时，不写注册表，不改 PATH。
 

```
============================================================
                   PostgreSQL 维护工具
  根目录: C:\huawei\ApplicationEnverment\postgresql
============================================================
  当前版本 : PostgreSQL 13.23
  程序目录 : ...\postgresql-13.23-1-windows-x64-binaries\pgsql
  数据目录 : ...\pgdata\13.23    [已初始化]
  监听端口 : 5432
  系统服务 : pgsql-13.23    [运行中]
  运行状态 : [运行中]  PID 6216  postgres.exe
------------------------------------------------------------
   [1] 状态详情      扫描本机所有 PostgreSQL 服务与端口
   [2] 选择版本      当前共发现 1 个版本
   [3] 安装          initdb 初始化 + 写配置 + 注册为系统服务
   [4] 启动
   [5] 停止
   [6] 重启
   [7] 卸载          停止并注销服务, 可选删除数据目录
   [8] 修改端口
   [9] 打开 psql 控制台
   [A] 解压新版本    从本目录下的 zip 包解压出新版本
   [B] 查看服务器日志
   [0] 退出
------------------------------------------------------------
请输入选项:
```

---

## 一、怎么下载

需要下载**两样东西**：PostgreSQL 官方绿色版二进制包，以及本脚本。

### 1. 下载 PostgreSQL 绿色版

打开官方下载页：<https://www.enterprisedb.com/download-postgresql-binaries>

在页面里找到你要的版本，点 **Windows x86-64** 那一列的下载按钮，会得到一个类似
`postgresql-13.23-1-windows-x64-binaries.zip` 的压缩包（约 300 MB）。

> 注意选「**binaries**」（免安装的绿色版），不是「installer」（安装包）。本工具管理的是绿色版。

### 2. 下载 pg-maint.bat

从仓库获取，二选一：

```bat
:: 方式 A —— 克隆仓库
git clone https://github.com/samwafgo/pg-maint.git

:: 方式 B —— 只下载脚本本身
curl -L -o pg-maint.bat https://raw.githubusercontent.com/samwafgo/pg-maint/main/pg-maint.bat
```

也可以直接在网页上打开 <https://github.com/samwafgo/pg-maint>，把 `pg-maint.bat` 另存为即可。

### 3. 摆成这个目录结构

新建一个工作目录（名字随意），把**脚本和 zip 包放在同一层**：

```
postgresql\                                      <- 工作目录, 名字随意
├─ pg-maint.bat                                  <- 本工具
├─ postgresql-13.23-1-windows-x64-binaries.zip   <- 官网下的绿色版包
├─ postgresql-13.23-1-windows-x64-binaries\      <- 解压后的目录(可由 [A] 自动生成)
│  └─ pgsql\
│     └─ bin\pg_ctl.exe
└─ pgdata\                                       <- 数据目录, 由 [3] 自动创建
   └─ 13.23\
```

脚本会**自动扫描自己所在目录**下的所有 PostgreSQL 版本（同时也会扫 `C:\Program Files\PostgreSQL\*`），所以你只管把包丢进来就行。

---

## 二、怎么使用

### 启动工具

**双击 `pg-maint.bat`** 即可。它会自动申请管理员权限（注册和启停 Windows 服务必须要管理员），你会看到窗口闪一下重开——这是正常的。

打开后顶部就是你最关心的三件事：**当前是哪个版本、端口是多少、有没有在跑**。

### 首次安装（选项 3）

如果 zip 还没解压，先选 **`[A]` 解压新版本**，脚本会列出目录里的 zip 包让你选，自动解压好。

然后选 **`[3]` 安装**，依次回答三个问题：

| 提问 | 默认值 | 说明 |
| --- | --- | --- |
| 请输入端口 | `5432` | 会先检查端口有没有被占用，占用了会告诉你是哪个进程 |
| 请输入 postgres 用户密码 | `postgres` | 超级用户密码，用于登录数据库 |
| 是否允许远程连接 | `N`（否） | 选 `y` 会监听所有网卡并放行外部 IP（仍需密码） |

确认后脚本会自动完成：`initdb` 初始化数据目录 → 写入配置 → 注册成 Windows 服务（启动类型：自动）→ 启动并等待就绪。

装完就能连了：

```bat
psql -h 127.0.0.1 -p 5432 -U postgres -d postgres
```

### 日常操作

| 选项 | 作用 |
| --- | --- |
| `[1]` 状态详情 | 扫描**全机**所有 PostgreSQL 服务和监听端口，包括不是本工具装的 |
| `[2]` 选择版本 | 多版本之间切换，选中的版本会记住 |
| `[3]` 安装 | 初始化 + 注册服务，已安装的会跳过 initdb 只补注册 |
| `[4]` `[5]` `[6]` | 启动 / 停止 / 重启 |
| `[7]` 卸载 | 停止并注销服务。删数据目录和删程序目录都需要**手动输入大写 `YES`** 二次确认，不会误删 |
| `[8]` 修改端口 | 改完可以选择立即重启生效 |
| `[9]` psql 控制台 | 直接打开命令行连上去 |
| `[A]` 解压新版本 | 从目录下的 zip 包解压出新版本 |
| `[B]` 查看日志 | 显示服务器日志最近 40 行，启动失败时看这里 |
| `[0]` 退出 | |

### 多版本并存

想再装一个 PostgreSQL 16？把它的 zip 丢进同一个目录，然后：

**`[A]` 解压 → `[2]` 切到新版本 → `[3]` 安装**

每个版本拥有**各自独立**的：

- 数据目录 `pgdata\<版本号>`（例如 `pgdata\16.4`）
- Windows 服务名 `pgsql-<版本号>`（例如 `pgsql-16.4`）
- 端口（安装时各自指定，别撞车就行）

所以 13 和 16 可以同时装、同时跑、互不干扰。数据目录**独立于二进制目录之外**，将来重新解压或升级二进制，数据不会被动到。

### 默认配置

| 项目 | 默认值 | 说明 |
| --- | --- | --- |
| 端口 | `5432` | 安装时可改，之后用 `[8]` 也能改 |
| 超级用户 | `postgres` | |
| 字符集 | `UTF8` | |
| locale | `C` | 中文 Windows 上 `UTF8` **必须**搭配 `locale=C`，否则 `initdb` 会直接报编码冲突 |
| 认证方式 | `md5` | 不用 `trust`，否则远程放行时会变成任意 IP 免密登录 |
| 数据目录 | `pgdata\<版本号>` | 与二进制分离 |
| 服务名 | `pgsql-<版本号>` | 启动类型：自动 |
| 日志 | `pgdata\<版本号>\log\` | 按天切分 |

### 运行环境

Windows 10 / 11。需要管理员权限（脚本会自己申请）。无其他依赖。

---

<div align="center">

### 🔥 SamWaf 出品

如果这个小工具帮到了你，欢迎关注公众号，获取更多开源项目与更新。

<img src="mp_samwaf.png" alt="微信搜一搜 · SamWaf开源防火墙" width="420" />

**微信搜一搜：SamWaf开源防火墙**

[![更多项目](https://img.shields.io/badge/更多开源项目-samwafgo-181717?logo=github&logoColor=white)](https://github.com/samwafgo?tab=repositories)
&nbsp;
[![官网](https://img.shields.io/badge/官网-samwaf.com-2ea44f)](https://samwaf.com)

<sub>Scan the QR code or search <b>SamWaf开源防火墙</b> on WeChat · More projects → <a href="https://github.com/samwafgo?tab=repositories">github.com/samwafgo</a></sub>

</div>
