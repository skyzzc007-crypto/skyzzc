# 新片影视 Android App

本项目不再依赖茶杯狐或任何单一影视网站，也不使用 Internet Archive。

- 独立 Flutter 中文界面，不是 WebView 套壳。
- 优先展示本周热门、正在上映、近一年新片、热播剧集和即将上映内容。
- TMDB API 提供影视资料、海报、上映日期、搜索和地区官方观看渠道。
- 按地区显示会员、免费、租赁、购买等官方观看入口。
- 不虚构播放源，不把未核实清晰度标为 4K。
- 不包含 archive.org 搜索、元数据、海报或播放地址。

首次启动需在“影视数据源”设置中粘贴自己的 TMDB API Key，可在 https://www.themoviedb.org/settings/api 申请。Key 仅保存在设备本地，不写入仓库。默认地区为中国大陆，可切换日本、美国、香港、台湾。

TMDB 只提供资料和部分平台观看入口，不托管电影视频。实际可看性、会员要求和清晰度以平台页面为准；本版本不提供未经授权的第三方视频文件。


## Active development branch
Build and feature work for the current release continues on `global-movies-hd`; the VPN application remains separate on `main`. The first milestone validates the Chinese UI, current-release discovery, search, local settings, and official watch-provider links before adding licensed direct-play adapters.
