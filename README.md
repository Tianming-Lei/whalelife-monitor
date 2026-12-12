# WhaleLife 状态监控（whalelife-monitor）

启动 / 停止 / 自动守护 / 一键状态：WhaleLife 本体 + 语音服务(5050)的保活与自检。
不依赖插件版本，WhaleLife 升级也不影响（这些是运行脚本，不是插件代码）。

> 上游与依赖 ｜ 上游 WhaleLife 主库：https://github.com/iinukami/whalelife （本模块是宿主运行层，不改插件代码）
## 文件

| 文件 | 作用 |
|---|---|
| `启动.bat` / `start-hidden.vbs` | 无窗口启动；默认**直连**（清空代理变量，防加速器退出后云端全挂） |
| `启动-走代理.bat` | 可选入口：探测 127.0.0.1:36600 在监听才设 `WHALE_USE_PROXY=1` 走代理 |
| `停止WhaleLife.bat` / `stop-whalelife.ps1` | WMI Terminate 停止（node/breeze 杀不掉时的可靠路径），连带停语音服务 5050 |
| `whale-watch.ps1` / `whale-watch-once.vbs` | 守护循环：探活 → 5 秒复探 → 节流(每小时 6 次) → 拉起；顺带管语音服务 5050 |
| `install-watch-task.ps1` / `watch-task-elevate.ps1` / `watchdog-on.bat` | 注册每 5 分钟计划任务（需 UAC 提权） |
| `uninstall-watch-task.ps1` / `watchdog-off.bat` | 卸载守护任务 |
| `status.bat` / `status.ps1` | WhaleLife / 守护任务 / ComfyUI / 语音 / 显存 一屏 |
| `apply.ps1` / `verify.ps1` | 补丁重打 + 38 项在位检查（检查清单跨模块，Torch 检查已放宽为 2.7+cu12x） |

## 怎么装

脚本默认路径是 `D:\whalelife`，直接复制到该目录即可；注册守护任务需要管理员（右键以管理员运行 `watchdog-on.bat`）。

## 踩坑约定（Windows）

- 带中文的 `.ps1` 必须 UTF-8 **带 BOM**（PS 5.1 按 GBK 读会吞引号、语法报错）
- `.bat` / `.vbs` 只允许 ASCII + CRLF；火绒会删含 MSXML 的 VBS
- 停进程统一 WMI Terminate（`breeze-server.exe` / node 的 `Stop-Process` 常报 Access denied）

## License

MIT
