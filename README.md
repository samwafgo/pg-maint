# pg-maint

**Portable PostgreSQL multi-version maintenance tool (Windows / single .bat)**

English · [中文](README.zh-CN.md)

A single batch file — under 25 KB — that turns the "unzip-and-go" PostgreSQL binaries on Windows into a menu-driven tool: **detect version, show port, check if running, install, start, stop, uninstall.** No runtime to install, no registry writes, no PATH changes.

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

> Heads-up: the menu itself is in Chinese. The digits and letters above are what you type — the [Everyday operations](#everyday-operations) table tells you what each one does.

---

## 1. How to download

You need **two things**: the official PostgreSQL binaries, and this script.

### 1.1 Get the PostgreSQL binaries

Open the official download page: <https://www.enterprisedb.com/download-postgresql-binaries>

Pick your version and click the download button in the **Windows x86-64** column. You will get a zip such as
`postgresql-13.23-1-windows-x64-binaries.zip` (~300 MB).

> Make sure you grab the **binaries** (the unzip-and-go build), not the **installer**. This tool manages the binaries build.

### 1.2 Get pg-maint.bat

Either way works:

```bat
:: Option A -- clone the repo
git clone https://github.com/samwafgo/pg-maint.git

:: Option B -- just grab the script
curl -L -o pg-maint.bat https://raw.githubusercontent.com/samwafgo/pg-maint/main/pg-maint.bat
```

Or simply open <https://github.com/samwafgo/pg-maint> in a browser and save `pg-maint.bat`.

### 1.3 Lay out the directory

Create a working folder (any name) and put **the script and the zip side by side**:

```
postgresql\                                      <- working folder, any name
├─ pg-maint.bat                                  <- this tool
├─ postgresql-13.23-1-windows-x64-binaries.zip   <- the zip you downloaded
├─ postgresql-13.23-1-windows-x64-binaries\      <- extracted (option [A] can do it for you)
│  └─ pgsql\
│     └─ bin\pg_ctl.exe
└─ pgdata\                                       <- data dirs, created by option [3]
   └─ 13.23\
```

The script **scans its own folder** for every PostgreSQL version it can find (plus `C:\Program Files\PostgreSQL\*`), so dropping a zip in is all it takes.

---

## 2. How to use

### Launch

**Double-click `pg-maint.bat`.** It requests administrator rights automatically — registering and controlling a Windows service needs them — so the window will blink and reopen once. That is expected.

The header answers the three questions you actually care about: **which version, which port, is it running.**

### First install (option 3)

If the zip is not extracted yet, run **`[A]`** first — the script lists the zips in the folder and unpacks the one you pick.

Then run **`[3]`** and answer three prompts:

| Prompt | Default | Notes |
| --- | --- | --- |
| Port | `5432` | Checked for conflicts first; if taken, it tells you which process holds it |
| Password for `postgres` | `postgres` | The superuser password |
| Allow remote connections | `N` (no) | `y` listens on all interfaces and permits external IPs (password still required) |

It then runs `initdb`, writes the config, registers a Windows service (start type: automatic), starts it and waits until the server is ready.

Connect with:

```bat
psql -h 127.0.0.1 -p 5432 -U postgres -d postgres
```

### Everyday operations

| Option | What it does |
| --- | --- |
| `[1]` | Status detail — scans the **whole machine** for PostgreSQL services and listening ports, including ones this tool did not install |
| `[2]` | Select version — switch between versions; the choice is remembered |
| `[3]` | Install — init + register; skips `initdb` if the data dir already exists |
| `[4]` `[5]` `[6]` | Start / Stop / Restart |
| `[7]` | Uninstall — stops and unregisters the service. Deleting the data dir or the binaries each require typing **`YES`** in capitals, so nothing is destroyed by accident |
| `[8]` | Change port — optionally restarts to apply |
| `[9]` | psql console — opens a client straight into the database |
| `[A]` | Extract a new version from a zip in the folder |
| `[B]` | View log — last 40 lines of the server log; start here when startup fails |
| `[0]` | Exit |

### Running several versions side by side

Want PostgreSQL 16 as well? Drop its zip into the same folder, then:

**`[A]` extract → `[2]` switch to it → `[3]` install**

Each version gets its **own**:

- data directory `pgdata\<version>` (e.g. `pgdata\16.4`)
- Windows service `pgsql-<version>` (e.g. `pgsql-16.4`)
- port (chosen at install time — just don't collide)

So 13 and 16 can be installed and running at the same time without interfering. The data directories live **outside** the binaries, so re-extracting or upgrading the binaries never touches your data.

### Defaults

| Item | Default | Notes |
| --- | --- | --- |
| Port | `5432` | Set at install, changeable later via `[8]` |
| Superuser | `postgres` | |
| Encoding | `UTF8` | |
| Locale | `C` | On a Chinese Windows, `UTF8` **must** be paired with `locale=C` or `initdb` aborts with an encoding mismatch |
| Auth | `md5` | Never `trust` — otherwise enabling remote access would mean passwordless login from any IP |
| Data dir | `pgdata\<version>` | Kept separate from the binaries |
| Service | `pgsql-<version>` | Start type: automatic |
| Logs | `pgdata\<version>\log\` | Rotated daily |

### Requirements

Windows 10 / 11. Administrator rights (the script asks for them itself). Nothing else.

---

<div align="center">

### 🔥 Made by SamWaf

Found this useful? Follow our WeChat official account for more open-source projects and updates.

<img src="mp_samwaf.png" alt="WeChat · SamWaf开源防火墙" width="420" />

**WeChat search: SamWaf开源防火墙**

[![More projects](https://img.shields.io/badge/More_projects-samwafgo-181717?logo=github&logoColor=white)](https://github.com/samwafgo?tab=repositories)
&nbsp;
[![Website](https://img.shields.io/badge/Website-samwaf.com-2ea44f)](https://samwaf.com)

<sub>Scan the QR code or search <b>SamWaf开源防火墙</b> on WeChat · More projects → <a href="https://github.com/samwafgo?tab=repositories">github.com/samwafgo</a></sub>

</div>
