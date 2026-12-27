# WhaleLife 启停与状态监控

## 2026.12.27.10 八模块合集更新

[下载八模块合集](https://github.com/Tianming-Lei/whalelife-monitor/raw/zip/dist-whalelife-suite.zip)。独立守护包未改动。

## 2026.12.27.9 八模块合集更新

[下载八模块合集](https://github.com/Tianming-Lei/whalelife-monitor/raw/zip/dist-whalelife-suite.zip)。新增可选的 Edge 晓晓优先和本机 Breeze 接管。独立守护包不变。

## 2026.12.27.8 八模块合集更新

[下载八模块合集](https://github.com/Tianming-Lei/whalelife-monitor/raw/zip/dist-whalelife-suite.zip)。QQ 私聊支持指定语音直发并核对送达回执，独立守护包不变。

## 2026.12.27.7 八模块合集更新

[下载八模块合集](https://github.com/Tianming-Lei/whalelife-monitor/raw/zip/dist-whalelife-suite.zip)。优化 Breeze 按需启动和 QQ 自查状态。独立守护包不变。

## 2026.12.27.6 八模块合集更新

[下载八模块合集](https://github.com/Tianming-Lei/whalelife-monitor/raw/zip/dist-whalelife-suite.zip)。QQ 自查先核对守护和插件日志，区分空闲关闭、未启用和失败记录。独立守护包保持 2026.12.26.8。

## 2026.12.27.5 八模块合集更新

[下载八模块合集](https://github.com/Tianming-Lei/whalelife-monitor/raw/zip/dist-whalelife-suite.zip)。加入 QQ 私聊任务承诺检查和只读自查。独立守护包保持 2026.12.26.8。

## 2026.12.27.4 八模块合集更新

[下载八模块合集](https://github.com/Tianming-Lei/whalelife-monitor/raw/zip/dist-whalelife-suite.zip)。画室支持智能负面词、全开、全关及沿用工作流预设。独立守护包保持 2026.12.26.8。

## 2026.12.27.3 八模块合集更新

[下载八模块合集](https://github.com/Tianming-Lei/whalelife-monitor/raw/zip/dist-whalelife-suite.zip)。画室增加按需补词、动态表情制作与当前 QQ 私聊回复。独立守护包保持 2026.12.26.8。

## 2026.12.27.2 八模块合集更新

[下载八模块合集](https://github.com/Tianming-Lei/whalelife-monitor/raw/zip/dist-whalelife-suite.zip)。图库批处理保留已有描述，按内容找图可同时搜索图片和表情。独立守护包仍为 2026.12.26.8。

## 2026.12.27.1 八模块合集更新

[下载八模块合集](https://github.com/Tianming-Lei/whalelife-monitor/raw/zip/dist-whalelife-suite.zip)。本次更新图库原图查看、临时图片复查和 QQ 收图提示。独立守护包保持 2026.12.26.8。

## 2026.12.26.8 Ollama 服务交接与恢复

- 旧服务还有连接时等待，包含正在等待首字节的请求、代理连接和正在建立的连接。桌面端重新打开后，两个服务可能共存到长连接释放。交接前再次检查服务身份、模型状态和连接，不承诺固定交接时间。
- 桌面交接和安装更新共用子进程时间检查。只排除创建时间明确早于当前服务的记录，时间不明时继续等待。
- 启动限流状态使用同目录原子替换，并保留 `.lastgood` 副本。两份都损坏时不猜进程归属，保留首份损坏记录，首小时最多尝试恢复一次。卸载守护时一起移入备份。选项 8 和 6 的版本校验已更新，未识别的改动仍会中止卸载。
- 后台启动尊重用户指定的八个显卡或后端选项，包括 `OLLAMA_IGPU_ENABLE`、`GPU_DEVICE_ORDINAL` 和启动器目录的 `use-default.txt`。快速路径只影响新服务进程。运行 `.\test-ollama-share.ps1` 可离线检查，测试使用固定的模拟日志与临时状态目录。
- 已使用 WhaleLife-OllamaLaunch 的用户可以把可选的 `install-links.ps1` 放到 `OllamaLaunch.exe` 旁。首次运行 `.\install-links.ps1 -ImportFrom '原备份目录'`，核验旧清单并将三个原始链接保存在启动器旁的 `original-links`。迁移后使用 `-Check` 查看，`-Undo` 恢复。改过设置的链接只还原目标，指向其他程序的链接跳过。普通补丁安装不会安装启动器或改动快捷方式。

## 2026.12.26.6 Ollama 桌面端重开后的服务切换

桌面端开启网络共享时，重开后可能暂时出现两个服务。旧连接仍在使用本机服务时，守护会等待连接自然释放。在桌面端启动后的 210 秒内，它会每隔约 2 秒复查连接，等待期间不占用推理锁。超过这段时间仍有请求时，保留旧服务，交给后续巡检继续检查。

桌面端刚开始监听时，HTTP 接口可能还没准备好。守护会为已确认身份的服务留出启动时间。仍需核对进程、签名、模型摘要和空闲状态，才会释放守护自己启动的重复服务。实际端口被其他程序占用、模型不同或身份不明时，原有保护继续生效。

沿用现有 WhaleLifeWatch 任务和网络设置。桌面端完全退出时，守护只恢复本机回环访问，网络共享在重新打开桌面端后恢复。升级后可等下一次巡检加载新脚本。解压后在 PowerShell 中运行 `.\test-ollama-share.ps1` 可离线检查等待、超时和冲突保护。

## 2026.12.26.5 Ollama 服务共用与识图修复

[八模块合集](https://github.com/Tianming-Lei/whalelife-monitor/raw/zip/dist-whalelife-suite.zip) 同步更新 QQ 静态图与 GIF 识别、图库临时引用和本地模型冷启动等待。

桌面端已开启网络共享时，Ollama 可能同时监听全部地址和单独的 127.0.0.1。启用保活后，守护会核对同一登录会话的桌面父进程、服务程序路径和签名、两个接口的版本与全部模型摘要。确认自己的服务进程号、创建时间、推理锁、连接及模型空闲情况后，只释放自己启动的重复服务，再从 127.0.0.1 复查可用性。

桌面端退出后，现有观察进程会检查并按需恢复本机服务。保留原定时任务。发现其他程序、模型不同或身份不明时保留原进程。守护不会开启网络共享，也不会更改已有的监听和防火墙设置。共用期间采用桌面端的模型和网络设置。

以 PowerShell 运行解压目录中的 `.\test-ollama-share.ps1` 可做离线检查。测试不启动或停止服务。

## 2026.12.26.4 云端识图与本地接管

更新了 [八模块合集](https://github.com/Tianming-Lei/whalelife-monitor/raw/zip/dist-whalelife-suite.zip) 的视听理解、图库和 QQ 辅助识图。可在硅基流动 Qwen3.5-4B 遇到临时错误时由本机 Ollama 接手一次。配置方法见合集 README。单独的守护脚本与安装清单保持原版。

## 2026.12.26.3 识图与媒体维护

zip 分支的 dist-whalelife-suite.zip 更新了 QQ、图库和 B 站的设置与查看能力。独立守护逻辑和版本保持不变。

## 2026.12.26.2 主动聊天与提醒恢复

zip 分支的 dist-whalelife-suite.zip 已更新 QQ 与自主性插件，支持按交流间隔唤醒、常见问候 6 小时去重和重启后 15 分钟内的未执行提醒补查。独立守护逻辑未改动。

## 2026.12.26.1 自主汇报去重

zip 分支中的 dist-whalelife-suite.zip 已更新 QQ 与自主性插件，支持重启后识别重复的随机汇报。正常回复、定时约定和续发不参与此过滤。独立守护逻辑未变。

## 2026.12.20.9 Ollama 安装与恢复

启用 Ollama 和共享守护后，WhaleLifeWatch 巡检时启动一个隐藏的 PowerShell 进程，每 1.5 秒检查一次。同一会话只保留一个观察进程，不新增计划任务。关闭共享守护、暂停 Ollama 或卸载后，观察进程自行退出。

- 识别当前会话 %LOCALAPPDATA%\Ollama 下的 OllamaSetup.exe。自动更新需要与启动时间匹配的 upgrade.log。手动覆盖安装还可通过安装器派生的临时向导识别，包括 Windows 短路径。仅有缓存或旧日志不会触发。其他路径的安装包请先手动暂停保活。
- 打开向导即暂停拉起。仅在确认保活服务早于安装器启动，进程身份、回环监听和接口均匹配，且无推理锁占用、已加载模型、活动连接或计算子进程时，才结束旧服务。长连接或模型常驻可能需要手动释放。
- 安装器退出、日志确认安装成功且无需重启，或手动向导启动安装后的桌面端时，等待 3 秒再复查。按安装器 PID 与创建时间记录收尾阶段，保护新启动的服务。端口短时冲突时有限重试，保留原签名校验和每小时启动限制。手动暂停优先。
- 仅在本次更新已由守护释放旧服务、安装器拉起的已签名桌面端在启动后 240 秒内出现至少 5 次近期启动失败、模型 blobs 目录不可访问，且守护的新服务健康、没有加载模型、所有已建立连接均来自该桌面端自身时，守护才会结束这个反复重试的桌面进程。安装期间请勿在自动弹出的窗口编辑内容。不会结束独立启动的桌面端。
- 仅在上述异常恢复后，若同一签名有效的临时安装进程没有主窗口、子进程，且连续 90 秒 CPU 和读写计数不变，守护会再次核对进程身份及新服务健康状态，结束该临时进程，使残留的启动器退出。监测最多持续 5 分钟。可在 logs/ollama-watch.log 查看恢复记录。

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
