# 第三方许可与变更说明

澜取 LanFetch 为 [mengangs/Cloudn](https://github.com/mengangs/Cloudn/tree/289586c48ada3ddd8656c95d589c84ee331da3fb) 的修改版，基于 v1.4.2 后一提交（仅更新 altstore.json），2026-12-24 起由 LanFetch 项目修改。保留文件头、版权声明、[GNU AGPL v3 全文](LICENSE) 与 [上游致谢及免责声明原文](docs/upstream/Cloudn-notices.md)。文件头标为 AGPL-3.0-or-later 的部分保留该标记。修改源码在 [开发分支](https://github.com/Darkspace-As/lanfetch/tree/codex/ios-cloudn-foundation) 提供，具体变更日期与差异见 Git 历史。

Cloudn README 第 239 行写明 AGPL，第 254 行另列非商业表述。二者关系未获权利人澄清。开发分支保留两项证据，不作商业许可结论。签名分发、商店条款、服务接口授权和资源使用权仍需单独核查。

* 本次按文件快照接入 Xcode 工程、Swift 包、测试与本地 HTTP 夹具、分享和实时活动扩展。更改应用标识与授权入口，移除受限解析、原作者 OAuth 标识、第三方应用登录密钥和相应用例。不导入上游工作流、签名分发源、联网巡检和宣传图。未引入 yt-dlp-ejs 及其捆绑脚本。
* CloudnKit 引用 YunX、OpenList 的协议设计和 yt-dlp 的页面处理，来源见对应文件头和上游致谢。Share/Upload/EC115.swift 的 115driver 移植另附 [SheltonZhu 声明和 MIT 许可](docs/licenses/115driver.txt)。
* [gdown](docs/licenses/gdown.txt)、[netdisk-fast-download](docs/licenses/netdisk-fast-download.txt)、[ParseHub](docs/licenses/ParseHub.txt)、[parse-video](docs/licenses/parse-video.txt) 的 MIT 文本，以及 [BaiduPCS-Go](docs/licenses/BaiduPCS-Go.txt)、[cloudpan189-api](docs/licenses/cloudpan189-api.txt) 的 Apache 文本一并保留。这些为文件头所指项目的许可快照，原参考版本未逐个固定。
* 平台图标沿用上游 Arcticons 衍生及自绘素材（[CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/)），Simple Icons 部分为 CC0，逐项范围见上游致谢。商标归原权利人。标题字体随附 [OFL 1.1](Cloudn/Resources/Fonts/NotoSerifSC-OFL.txt)。0.3.0 已替换应用图标和 Logo。冷蓝背景、白色向下箭头与 L 形托架由本项目使用 OpenAI ImageGen 生成，按相同图形生成深色与着色变体，导出 1024 像素不透明 PNG。未使用上游主图标作为输入。平台图标仍沿用上述来源和许可。
* 目录级比对与所有过滤文件见 [引入记录](docs/upstream/IMPORT.md)。UC 预览、口令服务和 Dropbox 身份在后续复核中处理。上游各站点网页协议标识和素材仍需按平台核实条款，不把上游服务授权视为可转让。
* [Woodearth](https://github.com/TinyXit/woodearth-downloader/tree/225d661e0dc5127d991a1378f53377f1457e795e) 为 Apache-2.0 的行为与格式参考。未引入 Android 工程或外置插件。
