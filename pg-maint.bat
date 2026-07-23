@echo off
rem ###########################################################################
rem #  DO NOT PUT ANY NON-ASCII TEXT ABOVE THE ":cp_ready" LABEL.
rem #
rem #  cmd.exe locks in the codepage it uses to READ this .bat at the moment the
rem #  cmd.exe process starts. On a Chinese Windows the console boots at 936, so
rem #  calling "chcp 65001" halfway down this file is too late: cmd then keeps
rem #  advancing the file pointer by CHARACTER count while the bytes are UTF-8
rem #  multi-byte. It drifts, swallows the leading "echo", and executes the tail
rem #  of every Chinese line as a command:
rem #      'xxx' is not recognized as an internal or external command
rem #
rem #  Fix: switch the codepage FIRST, then re-run this same file in a fresh
rem #  cmd.exe that boots with UTF-8 already active.
rem ###########################################################################
for /f "tokens=2 delims=:" %%c in ('chcp') do for /f "tokens=1" %%d in ("%%c") do set "_CP=%%d"
if "%_CP%"=="65001" goto :cp_ready
chcp 65001 >nul
for /f "tokens=2 delims=:" %%c in ('chcp') do for /f "tokens=1" %%d in ("%%c") do set "_CP=%%d"
rem  chcp failed (locked-down console): carry on rather than loop forever
if not "%_CP%"=="65001" goto :cp_ready
cmd /c ""%~f0" %*"
exit /b

:cp_ready
setlocal enabledelayedexpansion
title PostgreSQL 维护工具

rem ============================================================
rem  PostgreSQL 绿色版 多版本维护工具
rem  功能: 查看版本/端口/运行状态、切换版本、安装、启动、停止、卸载
rem
rem  目录约定: 把本脚本放在 PostgreSQL 根目录, 例如
rem      postgresql\pg-maint.bat                 <- 本脚本
rem      postgresql\postgresql-13.x-...\pgsql\bin\pg_ctl.exe
rem      postgresql\pgdata\13.23\                <- 自动创建的数据目录
rem  会自动扫描根目录下所有版本, 以及 C:\Program Files\PostgreSQL\*
rem ============================================================

rem ------------------- 可配置区 -------------------
set "ROOT=%~dp0"
if "%ROOT:~-1%"=="\" set "ROOT=%ROOT:~0,-1%"
set "CONF=%ROOT%\pg-maint.conf"
set "DATA_BASE=%ROOT%\pgdata"
set "EXTRA_DIR=%ProgramFiles%\PostgreSQL"
set "DEF_PORT=5432"
set "DEF_USER=postgres"
set "DEF_PASS=postgres"
rem ------------------------------------------------

rem ---------- 注册/启停服务需要管理员权限, 自动申请 UAC ----------
fltmc >nul 2>&1
if not errorlevel 1 goto :begin
if /i "%~1"=="elevated" (
    echo [警告] 未取得管理员权限, 注册服务和启停服务可能会失败。
    pause
    goto :begin
)
echo 正在申请管理员权限...
powershell -NoProfile -Command "try { Start-Process -FilePath '%~f0' -ArgumentList 'elevated' -Verb RunAs } catch { }"
exit /b

:begin
cd /d "%ROOT%"
call :scan_versions
call :load_conf


rem ============================ 主菜单 ============================
:menu
call :refresh_state
cls
echo ============================================================
echo                    PostgreSQL 维护工具
echo   根目录: %ROOT%
echo ============================================================
if not defined PGHOME (
    echo   [提示] 未发现任何 PostgreSQL 版本
    echo          请把绿色版解压到本目录, 或用选项 A 解压 zip 包
    goto :menu_list
)
echo   当前版本 : PostgreSQL !VER!
echo   程序目录 : !PGHOME!
echo   数据目录 : !PGDATA!    [!INIT!]
echo   监听端口 : !PORT!
echo   系统服务 : !SVC!    [!SVCSTATE!]
echo   运行状态 : [!RUNSTATE!]  !RUNINFO!
:menu_list
echo ------------------------------------------------------------
echo    [1] 状态详情      扫描本机所有 PostgreSQL 服务与端口
echo    [2] 选择版本      当前共发现 !VCNT! 个版本
echo    [3] 安装          initdb 初始化 + 写配置 + 注册为系统服务
echo    [4] 启动
echo    [5] 停止
echo    [6] 重启
echo    [7] 卸载          停止并注销服务, 可选删除数据目录
echo    [8] 修改端口
echo    [9] 打开 psql 控制台
echo    [A] 解压新版本    从本目录下的 zip 包解压出新版本
echo    [B] 查看服务器日志
echo    [0] 退出
echo ------------------------------------------------------------
set "CH="
set /p "CH=请输入选项: "
if "!CH!"=="1" call :do_status
if "!CH!"=="2" call :do_select
if "!CH!"=="3" call :do_install
if "!CH!"=="4" call :do_start
if "!CH!"=="5" call :do_stop
if "!CH!"=="6" call :do_restart
if "!CH!"=="7" call :do_uninstall
if "!CH!"=="8" call :do_port
if "!CH!"=="9" call :do_psql
if /i "!CH!"=="A" call :do_unzip
if /i "!CH!"=="B" call :do_log
if "!CH!"=="0" goto :end
goto :menu

:end
echo.
echo 再见。
endlocal
exit /b 0


rem ============================ 状态采集 ============================

rem 扫描所有可用版本, 结果放进 VDIR_n / VVER_n / VCNT
:scan_versions
set "VCNT=0"
for /d %%D in ("%ROOT%\*") do (
    if exist "%%~fD\pgsql\bin\pg_ctl.exe" call :add_ver "%%~fD\pgsql"
    if exist "%%~fD\bin\pg_ctl.exe"       call :add_ver "%%~fD"
)
if exist "%EXTRA_DIR%" (
    for /d %%D in ("%EXTRA_DIR%\*") do (
        if exist "%%~fD\bin\pg_ctl.exe" call :add_ver "%%~fD"
    )
)
exit /b

:add_ver
set "H=%~1"
for /l %%i in (1,1,%VCNT%) do if /i "!VDIR_%%i!"=="%H%" exit /b
set "V="
pushd "%H%\bin"
for /f "tokens=3" %%v in ('.\pg_ctl.exe --version') do set "V=%%v"
popd
if not defined V exit /b
set /a VCNT+=1
set "VDIR_!VCNT!=%H%"
set "VVER_!VCNT!=%V%"
exit /b

rem 读取上次选中的版本
:load_conf
set "PGHOME="
if exist "%CONF%" (
    for /f "usebackq tokens=1,* delims==" %%a in ("%CONF%") do (
        if /i "%%a"=="PGHOME" set "PGHOME=%%b"
    )
)
if defined PGHOME if not exist "!PGHOME!\bin\pg_ctl.exe" set "PGHOME="
if not defined PGHOME if %VCNT% GEQ 1 set "PGHOME=!VDIR_1!"
call :save_conf
exit /b

:save_conf
if defined PGHOME (
    > "%CONF%" echo PGHOME=!PGHOME!
)
exit /b

rem 计算 VER / BIN / PGDATA / SVC / PORT / INIT / SVCSTATE / RUNSTATE
:refresh_state
set "VER="
set "BIN="
set "PGDATA="
set "SVC="
set "PORT=%DEF_PORT%"
set "INIT=未初始化"
set "SVCSTATE=未注册"
set "RUNSTATE=未运行"
set "RUNINFO="
if not defined PGHOME exit /b
set "BIN=!PGHOME!\bin"
if not exist "!BIN!\pg_ctl.exe" ( set "PGHOME=" & exit /b )
pushd "!BIN!"
for /f "tokens=3" %%v in ('.\pg_ctl.exe --version') do set "VER=%%v"
popd
if not defined VER ( set "PGHOME=" & exit /b )
set "PGDATA=%DATA_BASE%\!VER!"
set "SVC=pgsql-!VER!"
if exist "!PGDATA!\PG_VERSION" set "INIT=已初始化"

rem 端口: 先看 postgresql.conf, 若 postmaster.pid 里的端口确实在监听则以它为准
if exist "!PGDATA!\postgresql.conf" call :read_conf_port
if exist "!PGDATA!\postmaster.pid" (
    call :read_pid_port
    if defined PPORT (
        call :is_listening !PPORT!
        if defined LPID set "PORT=!PPORT!"
    )
)

rem 服务状态
sc query "!SVC!" >nul 2>&1
if not errorlevel 1 (
    set "SVCSTATE=已停止"
    sc query "!SVC!" | findstr /c:"PENDING" >nul && set "SVCSTATE=正在切换"
    sc query "!SVC!" | findstr /c:"RUNNING" >nul && set "SVCSTATE=运行中"
)

rem 真实运行状态: 端口是否真的有人监听
call :is_listening !PORT!
if defined LPID (
    call :pid_name !LPID!
    set "RUNSTATE=运行中"
    set "RUNINFO=PID !LPID!  !PNAME!"
)
exit /b

rem 从 postgresql.conf 取端口, 后出现的覆盖先出现的, 与 PG 的语义一致
:read_conf_port
pushd "!PGDATA!"
for /f "usebackq tokens=1,* delims==" %%a in (`findstr /b /r /i /c:"port *=" postgresql.conf`) do (
    for /f "tokens=1 delims=#" %%x in ("%%b") do (
        for /f "tokens=1" %%y in ("%%x") do set "PORT=%%y"
    )
)
popd
exit /b

rem postmaster.pid: 第1行=PID 第4行=端口
:read_pid_port
set "PPORT="
set "PGPID="
set "N=0"
for /f "usebackq delims=" %%L in ("!PGDATA!\postmaster.pid") do (
    set /a N+=1
    if !N!==1 set "PGPID=%%L"
    if !N!==4 set "PPORT=%%L"
)
exit /b

rem 端口是否被监听, 是则 LPID=占用进程PID
:is_listening
set "LPID="
for /f "tokens=5" %%p in ('netstat -ano -p TCP ^| findstr /r /c:":%~1 .*LISTENING"') do set "LPID=%%p"
exit /b

:pid_name
set "PNAME="
for /f "tokens=1 delims=," %%n in ('tasklist /fi "PID eq %~1" /nh /fo csv 2^>nul') do set "PNAME=%%~n"
exit /b


rem ============================ 各项功能 ============================

:do_status
cls
echo ============================================================
echo                        状态详情
echo ============================================================
if defined PGHOME (
    echo [当前选中的实例]
    echo   版本     : PostgreSQL !VER!
    echo   程序目录 : !PGHOME!
    echo   数据目录 : !PGDATA!    [!INIT!]
    echo   配置文件 : !PGDATA!\postgresql.conf
    echo   端口     : !PORT!
    echo   服务     : !SVC!    [!SVCSTATE!]
    echo   运行     : [!RUNSTATE!]  !RUNINFO!
    if exist "!PGDATA!\PG_VERSION" (
        echo.
        echo [pg_ctl status]
        "!BIN!\pg_ctl.exe" status -D "!PGDATA!"
        echo.
        echo [pg_isready]
        "!BIN!\pg_isready.exe" -h 127.0.0.1 -p !PORT! -t 3
    )
)
echo.
echo [本机所有 PostgreSQL 相关服务]
powershell -NoProfile -Command "$s = Get-CimInstance Win32_Service | Where-Object { $_.Name -match 'postgre|pgsql' -or $_.PathName -match 'postgres|pgsql' }; if ($s) { $s | ForEach-Object { '  {0,-22} {1,-10} {2,-10} {3}' -f $_.Name, $_.State, $_.StartMode, $_.PathName } } else { '  none' }"
echo.
echo [正在监听的 PostgreSQL 端口]
powershell -NoProfile -Command "$r = Get-NetTCPConnection -State Listen -ErrorAction SilentlyContinue | ForEach-Object { $c = $_; $p = Get-Process -Id $c.OwningProcess -ErrorAction SilentlyContinue; if ($p -and $p.ProcessName -match 'postgres') { '  port {0,-7} addr {1,-18} pid {2,-8} {3}' -f $c.LocalPort, $c.LocalAddress, $p.Id, $p.Path } } | Sort-Object -Unique; if ($r) { $r } else { '  none' }"
echo.
echo [PATH 中的 psql]
where psql 2>nul || echo   未在 PATH 中找到 psql
echo.
pause
exit /b


:do_select
cls
echo ============================================================
echo                        选择版本
echo ============================================================
call :scan_versions
if %VCNT%==0 (
    echo   未发现任何 PostgreSQL 版本。
    pause
    exit /b
)
for /l %%i in (1,1,%VCNT%) do (
    set "MARK= "
    if /i "!VDIR_%%i!"=="!PGHOME!" set "MARK=*"
    echo   !MARK! [%%i]  PostgreSQL !VVER_%%i!    !VDIR_%%i!
)
echo.
echo   带 * 号的为当前选中的版本
set "SEL="
set /p "SEL=请输入编号, 直接回车取消: "
if "!SEL!"=="" exit /b
echo(!SEL!|findstr /r /x "[0-9][0-9]*" >nul
if errorlevel 1 ( echo 编号不合法。 & pause & exit /b )
if !SEL! LSS 1 ( echo 编号超出范围。 & pause & exit /b )
if !SEL! GTR %VCNT% ( echo 编号超出范围。 & pause & exit /b )
for %%i in (!SEL!) do set "PGHOME=!VDIR_%%i!"
call :save_conf
echo.
echo 已切换到: !PGHOME!
pause
exit /b


:do_install
cls
echo ============================================================
echo                     安装 / 初始化
echo ============================================================
if not defined PGHOME ( echo 请先选择一个版本。 & pause & exit /b )
echo   版本     : PostgreSQL !VER!
echo   程序目录 : !PGHOME!
echo   数据目录 : !PGDATA!
echo   服务名   : !SVC!
echo.

if exist "!PGDATA!\PG_VERSION" (
    echo   [提示] 数据目录已初始化, 将跳过 initdb, 只做服务注册。
    echo.
    goto :inst_service
)
if exist "!PGDATA!\*" (
    echo   [错误] 数据目录已存在但不是有效的 PG 数据目录, 请先手动清理:
    echo          !PGDATA!
    pause
    exit /b
)

rem ---- 端口 ----
set "IPORT="
set /p "IPORT=请输入端口, 直接回车用 %DEF_PORT%: "
if "!IPORT!"=="" set "IPORT=%DEF_PORT%"
echo(!IPORT!|findstr /r /x "[1-9][0-9]*" >nul
if errorlevel 1 ( echo 端口不合法。 & pause & exit /b )
if !IPORT! GTR 65535 ( echo 端口不合法。 & pause & exit /b )
call :is_listening !IPORT!
if defined LPID (
    call :pid_name !LPID!
    echo   [错误] 端口 !IPORT! 已被 PID !LPID! !PNAME! 占用, 请换一个端口。
    pause
    exit /b
)

rem ---- 密码 ----
set "IPW="
set /p "IPW=请输入 postgres 用户密码, 直接回车用 %DEF_PASS%: "
if "!IPW!"=="" set "IPW=%DEF_PASS%"

rem ---- 是否允许远程连接 ----
set "IREM="
set /p "IREM=是否允许远程连接, 监听所有网卡 [y/N]: "
set "LADDR=localhost"
if /i "!IREM!"=="y" set "LADDR=*"

echo.
echo ------------------------------------------------------------
echo   即将执行 initdb, 字符集 UTF8, locale C, 认证方式 md5
echo   端口 !IPORT!   超级用户 %DEF_USER%   监听 !LADDR!
echo ------------------------------------------------------------
set "OK="
set /p "OK=确认开始? [Y/n]: "
if /i "!OK!"=="n" exit /b

if not exist "%DATA_BASE%" md "%DATA_BASE%"
set "PWF=%TEMP%\pgpw_%RANDOM%.tmp"
> "!PWF!" echo(!IPW!
"!BIN!\initdb.exe" -D "!PGDATA!" -U %DEF_USER% -A md5 -E UTF8 --locale=C --pwfile="!PWF!"
set "RC=!errorlevel!"
del /f /q "!PWF!" >nul 2>&1
if not "!RC!"=="0" (
    echo.
    echo   [错误] initdb 失败, 错误码 !RC!
    pause
    exit /b
)

rem ---- 写入配置 ----
if not exist "!PGDATA!\log" md "!PGDATA!\log"
>> "!PGDATA!\postgresql.conf" echo(
>> "!PGDATA!\postgresql.conf" echo # ---- appended by pg-maint.bat, the last value wins ----
>> "!PGDATA!\postgresql.conf" echo port = !IPORT!
>> "!PGDATA!\postgresql.conf" echo listen_addresses = '!LADDR!'
>> "!PGDATA!\postgresql.conf" echo max_connections = 200
>> "!PGDATA!\postgresql.conf" echo logging_collector = on
>> "!PGDATA!\postgresql.conf" echo log_directory = 'log'
>> "!PGDATA!\postgresql.conf" echo log_filename = 'postgresql-%%Y-%%m-%%d.log'
>> "!PGDATA!\postgresql.conf" echo log_rotation_age = 1d
>> "!PGDATA!\postgresql.conf" echo timezone = 'Asia/Shanghai'

if /i "!LADDR!"=="*" (
    rem 沿用 initdb 为本机连接生成的认证方式, 保证与密码加密方式匹配
    set "HBAM=md5"
    for /f "tokens=5" %%m in ('findstr /c:"127.0.0.1/32" "!PGDATA!\pg_hba.conf"') do set "HBAM=%%m"
    >> "!PGDATA!\pg_hba.conf" echo(
    >> "!PGDATA!\pg_hba.conf" echo # ---- appended by pg-maint.bat : allow remote access ----
    >> "!PGDATA!\pg_hba.conf" echo host    all             all             0.0.0.0/0               !HBAM!
    echo   已允许远程连接, 认证方式 !HBAM!
)
echo   数据目录初始化完成。

:inst_service
sc query "!SVC!" >nul 2>&1
if not errorlevel 1 (
    echo   服务 !SVC! 已存在, 跳过注册。
) else (
    "!BIN!\pg_ctl.exe" register -N "!SVC!" -D "!PGDATA!" -S auto
    if errorlevel 1 (
        echo   [错误] 注册服务失败, 请确认是以管理员身份运行。
        pause
        exit /b
    )
    sc description "!SVC!" "PostgreSQL !VER! - managed by pg-maint.bat" >nul 2>&1
    echo   服务 !SVC! 注册成功, 启动类型: 自动。
)
call :read_conf_port
echo.
echo ------------------------------------------------------------
echo   安装完成
echo   连接命令: psql -h 127.0.0.1 -p !PORT! -U %DEF_USER% -d postgres
echo ------------------------------------------------------------
set "OK="
set /p "OK=现在启动服务? [Y/n]: "
if /i "!OK!"=="n" ( pause & exit /b )
call :svc_start
pause
exit /b


:do_start
if not defined PGHOME ( echo 请先选择一个版本。 & pause & exit /b )
if not exist "!PGDATA!\PG_VERSION" ( echo 尚未初始化, 请先执行选项 3 安装。 & pause & exit /b )
if "!RUNSTATE!"=="运行中" ( echo 已经在运行中, PID !LPID!。 & pause & exit /b )
call :svc_start
pause
exit /b

:svc_start
echo.
sc query "!SVC!" >nul 2>&1
if not errorlevel 1 (
    net start "!SVC!"
) else (
    echo 服务未注册, 改用 pg_ctl 直接启动...
    if not exist "!PGDATA!\log" md "!PGDATA!\log"
    "!BIN!\pg_ctl.exe" -D "!PGDATA!" -l "!PGDATA!\log\startup.log" -w start
)
call :wait_ready
exit /b

:wait_ready
echo 正在等待数据库就绪...
for /l %%i in (1,1,20) do (
    "!BIN!\pg_isready.exe" -h 127.0.0.1 -p !PORT! -t 1 >nul 2>&1
    if not errorlevel 1 (
        echo [成功] PostgreSQL !VER! 已就绪, 端口 !PORT!
        exit /b 0
    )
    timeout /t 1 /nobreak >nul
)
echo [失败] 等待超时, 请用选项 B 查看日志。
exit /b 1


:do_stop
if not defined PGHOME ( echo 请先选择一个版本。 & pause & exit /b )
echo.
call :svc_stop
pause
exit /b

:svc_stop
sc query "!SVC!" >nul 2>&1
if not errorlevel 1 (
    net stop "!SVC!"
) else (
    echo 服务未注册, 改用 pg_ctl 直接停止...
    "!BIN!\pg_ctl.exe" -D "!PGDATA!" -m fast -w stop
)
exit /b


:do_restart
if not defined PGHOME ( echo 请先选择一个版本。 & pause & exit /b )
echo.
call :svc_stop
call :svc_start
pause
exit /b


:do_uninstall
cls
echo ============================================================
echo                          卸载
echo ============================================================
if not defined PGHOME ( echo 请先选择一个版本。 & pause & exit /b )
echo   版本     : PostgreSQL !VER!
echo   服务名   : !SVC!    [!SVCSTATE!]
echo   数据目录 : !PGDATA!
echo   程序目录 : !PGHOME!
echo.
echo   第一步只会 停止服务 并 注销服务, 不会动数据。
set "OK="
set /p "OK=确认继续? [y/N]: "
if /i not "!OK!"=="y" exit /b

sc query "!SVC!" >nul 2>&1
if not errorlevel 1 (
    echo   正在停止服务...
    net stop "!SVC!" >nul 2>&1
    echo   正在注销服务...
    "!BIN!\pg_ctl.exe" unregister -N "!SVC!"
    if errorlevel 1 sc delete "!SVC!" >nul 2>&1
    echo   服务已注销。
) else (
    echo   服务未注册, 跳过。
)

echo.
echo   [危险] 是否删除数据目录? 该目录下所有数据库将永久丢失。
echo          !PGDATA!
set "OK2="
set /p "OK2=确认删除请输入大写 YES, 其他任意键跳过: "
if "!OK2!"=="YES" (
    rd /s /q "!PGDATA!" 2>nul
    echo   数据目录已删除。
) else (
    echo   已保留数据目录。
)

echo.
echo   [危险] 是否删除程序目录, 即解压出来的二进制文件?
echo          !PGHOME!
set "PGROOTOK="
echo(!PGHOME!|findstr /b /i /c:"%ROOT%\" >nul && set "PGROOTOK=1"
if not defined PGROOTOK (
    echo   该目录不在本工具管理的根目录下, 出于安全不予删除, 请手动处理。
    goto :uninst_end
)
set "OK3="
set /p "OK3=确认删除请输入大写 YES, 其他任意键跳过: "
if "!OK3!"=="YES" (
    for %%P in ("!PGHOME!") do set "PARENT=%%~dpP"
    rd /s /q "!PGHOME!" 2>nul
    rd "!PARENT!" 2>nul
    echo   程序目录已删除。
    set "PGHOME="
    del /f /q "%CONF%" >nul 2>&1
    call :scan_versions
    call :load_conf
) else (
    echo   已保留程序目录。
)

:uninst_end
echo.
echo   卸载流程结束。
pause
exit /b


:do_port
cls
echo ============================================================
echo                        修改端口
echo ============================================================
if not defined PGHOME ( echo 请先选择一个版本。 & pause & exit /b )
if not exist "!PGDATA!\postgresql.conf" ( echo 尚未初始化, 请先执行选项 3 安装。 & pause & exit /b )
echo   当前端口 : !PORT!
echo.
set "NP="
set /p "NP=请输入新端口, 直接回车取消: "
if "!NP!"=="" exit /b
echo(!NP!|findstr /r /x "[1-9][0-9]*" >nul
if errorlevel 1 ( echo 端口不合法。 & pause & exit /b )
if !NP! GTR 65535 ( echo 端口不合法。 & pause & exit /b )
if "!NP!"=="!PORT!" ( echo 与当前端口相同, 无需修改。 & pause & exit /b )
call :is_listening !NP!
if defined LPID (
    call :pid_name !LPID!
    echo   [错误] 端口 !NP! 已被 PID !LPID! !PNAME! 占用。
    pause
    exit /b
)
>> "!PGDATA!\postgresql.conf" echo port = !NP!
echo   已写入 postgresql.conf, 重启后生效。
set "OK="
set /p "OK=现在重启使其生效? [Y/n]: "
if /i "!OK!"=="n" ( pause & exit /b )
call :svc_stop
set "PORT=!NP!"
call :svc_start
pause
exit /b


:do_psql
if not defined PGHOME ( echo 请先选择一个版本。 & pause & exit /b )
if not exist "!BIN!\psql.exe" ( echo 未找到 psql.exe。 & pause & exit /b )
cls
echo 正在连接: psql -h 127.0.0.1 -p !PORT! -U %DEF_USER% -d postgres
echo 退出请输入 \q
echo ------------------------------------------------------------
set "PGCLIENTENCODING=UTF8"
"!BIN!\psql.exe" -h 127.0.0.1 -p !PORT! -U %DEF_USER% -d postgres
echo ------------------------------------------------------------
pause
exit /b


:do_unzip
cls
echo ============================================================
echo                    从 zip 包解压新版本
echo ============================================================
set "ZCNT=0"
for %%F in ("%ROOT%\*.zip") do (
    set /a ZCNT+=1
    set "ZF_!ZCNT!=%%~fF"
    set "ZN_!ZCNT!=%%~nF"
    echo   [!ZCNT!] %%~nxF
)
if %ZCNT%==0 (
    echo   本目录下没有 zip 包: %ROOT%
    echo   可从 https://www.enterprisedb.com/download-postgresql-binaries 下载
    pause
    exit /b
)
echo.
set "ZS="
set /p "ZS=请输入编号, 直接回车取消: "
if "!ZS!"=="" exit /b
echo(!ZS!|findstr /r /x "[0-9][0-9]*" >nul
if errorlevel 1 ( echo 编号不合法。 & pause & exit /b )
if !ZS! LSS 1 ( echo 编号超出范围。 & pause & exit /b )
if !ZS! GTR %ZCNT% ( echo 编号超出范围。 & pause & exit /b )
for %%i in (!ZS!) do (
    set "ZSEL=!ZF_%%i!"
    set "ZDEST=%ROOT%\!ZN_%%i!"
)
if exist "!ZDEST!" ( echo 目标目录已存在: !ZDEST! & pause & exit /b )
echo.
echo   正在解压到 !ZDEST! , 大包可能需要几分钟...
md "!ZDEST!"
where tar >nul 2>&1
if not errorlevel 1 (
    tar -xf "!ZSEL!" -C "!ZDEST!"
) else (
    powershell -NoProfile -Command "Expand-Archive -LiteralPath '!ZSEL!' -DestinationPath '!ZDEST!' -Force"
)
if errorlevel 1 ( echo   [错误] 解压失败。 & pause & exit /b )
call :scan_versions
echo   解压完成, 当前共发现 !VCNT! 个版本, 请用选项 2 切换过去再执行选项 3 安装。
pause
exit /b


:do_log
cls
if not defined PGHOME ( echo 请先选择一个版本。 & pause & exit /b )
set "LOGDIR=!PGDATA!\log"
if not exist "!LOGDIR!" ( echo 没有日志目录: !LOGDIR! & pause & exit /b )
set "LATEST="
for /f "delims=" %%F in ('dir /b /o-d "!LOGDIR!\*.log" 2^>nul') do (
    if not defined LATEST set "LATEST=!LOGDIR!\%%F"
)
if not defined LATEST ( echo 日志目录下暂无日志文件。 & pause & exit /b )
echo 日志文件: !LATEST!
echo ------------------------- 最近 40 行 -------------------------
powershell -NoProfile -Command "Get-Content -LiteralPath '!LATEST!' -Tail 40 -Encoding UTF8"
echo ------------------------------------------------------------
pause
exit /b
