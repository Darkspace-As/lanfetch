# 第一批规则包

本目录的规则和测试数据由 LanFetch 项目创建，使用 AGPL-3.0-or-later。三个包均只包含 plugin.json。sample 与 sample-deflate 内容相同，分别以 Store、Deflate 编码。sample-v2 将版本号提高到 2，用于升级与回滚测试。输入 https://files.example.org/share，选择 hd，授权码使用 test。域名为保留示例域，仅在 RulePluginTests 的本地模拟传输中返回资源。请勿向样例提交真实凭据。

导入到应用可检查权限预览、启停与原包导出。要用自己的 HTTPS 服务，在打包前修改规则中的域名、登录路径、成功标记和返回 JSON 字段。仅支持单站、无重定向的匿名直链。省略 login 时同步移除 login 权限。无 config 时将步骤 URL 设为 $url。用 Python zipfile 写入根条目，禁止加密、注释、额外字段与其他文件。
