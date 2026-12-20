# WhaleLife 启停与状态监控

## 2026.12.20.8 Ollama 自动更新

启用 Ollama 和共享守护后，WhaleLifeWatch 巡检时启动一个隐藏的 PowerShell 进程，每 1.5 秒检查一次。同一会话只保留一个观察进程，不新增计划任务。停止共享守护、暂停 Ollama 或卸载后，观察进程会自行退出。

- 仅识别当前会话中位于 %LOCALAPPDATA%\Ollama 的 OllamaSetup.exe 和本次安装生成的 upgrade.log。下载缓存、旧日志、其他目录的手动安装包不会触发。安装器路径、日志格式变更或无法读取时，请先手动暂停保活。
- 更新期间暂停拉起。仅对保活启动且 PID、创建时间、路径、回环监听、接口检查均匹配的服务，在推理锁空闲、没有已加载模型、活动连接及其他工作进程时结束进程。外部服务、托盘和安装器不会被结束。长连接或模型常驻可能需要手动释放。
- 安装器退出（包括取消或回滚），或本次日志确认安装成功且无需重启后，等待 3 秒再复查。仅在开关仍开启时恢复原有签名校验和启动限流。日志见 logs/ollama-watch.log。若服务仍在，直接复用。

## 2026.12.20.7 本地推理内存保护

针对内存不超过 24 GiB 的 Windows 电脑。建议同时更新 vision-plugin、studio-image、edge-tts-voice-monitor、whalelife-monitor 或使用八模块合集。更新后重载视觉、画室和语音插件，并重启显卡闲置守护。无需新计划任务。

- 同一 Windows 会话内，本地 Ollama 的 qwen3.5:2b / 4b 识图、画室回环 ComfyUI 绘图和回环 Breeze 常规语音合成使用同一互斥锁。排队最多 60 秒，等待计入调用超时。独立客户端和其他工作流不受该锁约束。
- 通过系统 PowerShell 检查 Windows 剩余提交额度。4B、2B、语音冷启动分别预留 7168、5120、5632 MiB，检测到已有对应服务进程时预留 2048 MiB。进程检测只是估计。余量不足最多再等 16 秒，仍不足则返回提示。识图模型空闲保留时间缩短到 12 秒，连续调用仍能复用。不会自动重发失败请求。
- 显卡守护在本地推理占用锁或 Ollama 有活动连接时延后卸载。低内存保护可降低并发压力，不能保证消除推理引擎内部的批处理断言。未修改系统分页文件、驱动或 Ollama 程序。

此包更新统一卸载工具的显卡守护校验值。识图、绘图与语音的改动随其各自补丁及合集发布。

## 2026.12.20.6 Ollama 保活

在鲸鱼目录的 PowerShell 中运行下列命令。使用已有 WhaleLifeWatch 登录和每 5 分钟巡检，不另建任务。首次部署请先安装同版本的 whalelife-monitor 或合集，按说明开启共享守护并启动鲸鱼。安装包默认不替你启用 Ollama，不修改登录快捷方式。

```powershell
.\watch-ollama.ps1 -Action Enable
.\watch-ollama.ps1
```

- 依次查找当前用户的 Programs\Ollama 安装目录和 PATH 中的 ollama.exe。新启动前校验 Ollama Inc. 签名，仅监听 127.0.0.1:11434，禁用云端，使用 4096 上下文。请预先安装 qwen3.5:4b。此脚本不下载、预加载模型或修改鲸鱼的模型设置。
- 手动停止鲸鱼并撤销启动标记后不再拉起服务。端口冲突、服务未就绪或缺少模型时只记录状态，不结束已有进程。每小时最多尝试启动 6 次，见 logs/ollama-watch.log。已有托盘自启时建议只保留一个启动入口。
- 暂停用 `.\watch-ollama.ps1 -Action Pause`，恢复用 Enable。卸载鲸鱼守护.bat 的 8 号项仅移除 Ollama 保活，6 号项卸载全部守护。均保留模型和当前运行的 Ollama。搭配 QQ 保活时请一并升级 qq-keepalive。

## 2026.12.20.5 合集更新

八模块合集同步 Qwen 3.5 本地识图优化，推荐 4B。守护程序逻辑保持不变。

## 2026.12.20.4 本机视觉验证

合集同步更新视觉插件的临时文件清理与图片类型识别。

## 2026.12.20.3 功能实测

zip 分支中的 dist-whalelife-suite.zip 同步更新群聊卡片解析和视觉输入校验。本次未修改守护逻辑。

## 2026.12.20.2 更新与卸载

安装后请保留本目录和鲸鱼 backups 下的安装记录。双击本包的 **卸载补丁.bat**，按编号选择匹配的安装记录，输入大写 YES 确认。自定义目录使用 PowerShell 运行 `.\remove-module.ps1 -Root '鲸鱼目录' -ComfyRoot 'ComfyUI目录'`。先关闭对应程序和守护任务，保留脚本供校验。多个包共享文件时按安装的逆序恢复。恢复前会再次备份，发现未知修改即停止。合集按整次安装还原。没有安装记录时不能自动还原手工覆盖的文件。

### 共享守护

- 核对 D:\whalelife、D:\nodejs\node-v24.24.0-win-x64 及语音路径。先按下文预检、安装并重启鲸鱼。需要自启时使用 watchdog-on.bat，登录和每五分钟巡检共用 WhaleLifeWatch。安装脚本本身不会注册任务。使用 watchdog-off.bat 注销任务。显卡和 Breeze 的登录脚本需单独配置，勿重复添加。
- watch-host.ps1、watch-edge.ps1 分别处理主程序和 Edge TTS。全模块保活依赖 watch-modules.mjs 以及配套 core/runtime.ts 和 core/plugin-process.ts。遇到短暂的宿主卡顿会复核心跳。巡检只尝试恢复已启用、失败的外部插件，先等 3.5 秒再复查，逐项检查依赖与恢复结果。同一模块每 15 分钟最多尝试一次，每小时最多三次。失败记录见 logs/modules-watch.log（UTC）。不会重放中断的动作。
- QQ 主连接由 qq-keepalive 包负责。安装该包后运行 QQ保活管理.bat 选择 2 开启共享保活。口令从本机配置读取，不需要写在脚本中。请勿再添加独立 QQ 任务。
- 在鲸鱼目录运行 **卸载鲸鱼守护.bat**。1 至 5 依次对应主程序、Edge TTS、QQ、显卡、Breeze，7 单独移除智能保活，8 单独移除 Ollama 保活，6 卸载全部守护。输入 YES 才会执行。注销共享任务时使用同一账户以管理员身份运行。保留主干防误判修复。若要还原安装前的所有文件，请先用 watchdog-off.bat 注销任务，移出自己添加的登录脚本，再从原安装包使用卸载补丁入口。
- 核心文件只匹配清单列明的版本。上游更新后若校验失败，请保留新文件并手动合并，勿强制替换。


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
| watch-ollama.ps1 | watch-ollama.ps1 |
| whale-watch.ps1 | whale-watch.ps1 |
| 停止WhaleLife.bat | 停止WhaleLife.bat |
| 启动-走代理.bat | 启动-走代理.bat |
| 启动.bat | 启动.bat |
| watch-host.ps1 | watch-host.ps1 |
| watch-edge.ps1 | watch-edge.ps1 |
| remove-watch.ps1 | remove-watch.ps1 |
| 卸载鲸鱼守护.bat | 卸载鲸鱼守护.bat |
| plugin-process.ts | core/plugin-process.ts |
| runtime.ts | core/runtime.ts |
| watch-modules.mjs | watch-modules.mjs |
