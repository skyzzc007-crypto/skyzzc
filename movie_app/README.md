# 4K影视中心

独立 Flutter Android 应用，优先搜索 Internet Archive 中带有公共领域或 Creative Commons 开放许可标识的电影条目，并尝试播放可用 MP4 文件。

- 中文影视搜索界面
- 仅显示可识别开放许可标识的目录条目
- 查询影片元数据并寻找 MP4 播放文件
- Android 原生视频解码播放
- 独立 movie-app 分支，不修改 VPN 主分支

## 限制
- 不抓取或转发未经授权的盗播源。
- 具体条目的权利状态仍应核实上传者提供的许可信息。
- 4K 仅在原始文件为 4K、网络带宽和手机解码能力足够时可用；不会将低清视频伪装成 4K。
- MVP 当前解析 MP4；HLS、自适应码率、字幕和更多开放目录待后续迭代。


Build pipeline refreshed after correcting Dart syntax and removing the generated stale test scaffold. CI now formats and analyzes the app before compiling the ARM64 APK.
