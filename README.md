# WhaleLife 启停与状态监控

使用 status.bat 查看状态。启动.bat 默认直连，启动-走代理.bat 供本地代理可用时使用。watchdog-on.bat 和 watchdog-off.bat 用于管理计划任务，安装脚本不自动启用任务。停止WhaleLife.bat 负责有意停止。守护脚本核对进程身份和启动标记，避免误停其他程序。脚本包含 D:\whalelife、Node 路径及语音服务路径假设，启用前核实。只要一套 WhaleLifeWatch 计划任务。zip 分支另含八模块合集 dist-whalelife-suite.zip。

登录启动和每五分钟巡检共用一个任务。更新脚本后运行 watchdog-on.bat 注册当前用户登录触发器。若已有默认巡检任务且没有修改任务的权限，可将 whale-watch-once.vbs 复制到当前用户的 shell:startup 文件夹，命名为 WhaleLifeWatch.vbs。此入口仅在默认任务启用且没有登录触发器时工作，移除该副本即可撤销。手动停止后不会自动启动。登录入口在 logs/whale-watch.log 记录开机时间和检查结果。

## 安装与恢复

2026.12.20 社区修改版，源自 [WhaleLife](https://github.com/iinukami/whalelife)。请保留许可与来源说明。对照版本为 core 0.1.16、gallery 0.1.4、vision 0.5.0、QQ 0.26.0、群聊 0.6.10、Studio 0.2.26。其他版本先手工合并。旧版本可在 before-20261220 标签查看。

下载本仓库 main 或 zip 分支内的模块压缩包，完整解压。在目录中打开 Windows PowerShell。先预检，再停止受影响的程序并应用。默认目录为 D:\whalelife 和 D:\ComfyUI。可用 -Root 和 -ComfyRoot 指定目标，启动器内置路径需另行核对。

```powershell
.\apply.ps1 -DryRun
.\apply.ps1
.\verify.ps1
```

manifest.json 列出源文件、安装位置和已知版本哈希。发现未知版本会停止，不要绕过检查。脚本会备份改动文件到鲸鱼根目录下的 backups 并输出路径。需要回滚时先停止相关程序，再运行 .\apply.ps1 -Restore '对应备份目录'。多模块按安装逆序恢复。校验只能检查一致性，不能证明文件来源。安装后重新启动对应进程。

## 对应文件

| 仓库文件 | 安装位置 |
|---|---|
| install-watch-task.ps1 | install-watch-task.ps1 |
| start-hidden.vbs | start-hidden.vbs |
| status.bat | status.bat |
| status.ps1 | status.ps1 |
| stop-whalelife.ps1 | stop-whalelife.ps1 |
| uninstall-watch-task.ps1 | uninstall-watch-task.ps1 |
| watch-task-elevate.ps1 | watch-task-elevate.ps1 |
| watchdog-off.bat | watchdog-off.bat |
| watchdog-on.bat | watchdog-on.bat |
| whale-watch-once.vbs | whale-watch-once.vbs |
| whale-watch.ps1 | whale-watch.ps1 |
| 停止WhaleLife.bat | 停止WhaleLife.bat |
| 启动-走代理.bat | 启动-走代理.bat |
| 启动.bat | 启动.bat |
