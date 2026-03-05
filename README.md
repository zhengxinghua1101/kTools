# kTools（K-工具箱）

一个基于 SwiftUI + Vision 的 macOS 工具，用于批量识别图片中的项目编码，并提供修正方向、复制编码、重命名文件等操作。
<img src="https://github.com/zhengxinghua1101/kTools/blob/main/doc/image.png" width="500" height="800" alt="" />

## 功能

- 拖拽一张或多张图片进行 OCR 识别
- 自动提取 `DOC-MP-xxxxx` 格式编码
- 显示截取缩略图与预览图
- 单张/批量修正图片方向（覆盖原图）
- 单张/批量复制编码
- 单张/批量重命名文件
- 清空当前会话数据（Clear）

## 环境要求

- macOS
- Xcode 16+
- Swift 5+

## 运行方式

1. 打开工程：
   - `kTools.xcodeproj`
2. 选择 `kTools` target 与运行设备（My Mac）
3. 运行后，将图片拖入窗口上方区域

## 目录结构

```text
kTools/
  ContentView.swift
  kToolsApp.swift
  Item.swift
  icongen.swift
  Assets.xcassets/
kTools.xcodeproj/
```

## 使用说明

- 图片识别后会在列表展示：序号、截取图、预览图、识别编码、操作按钮。
- 当图片方向判定异常时，才会显示“修正”。
- 底部“一键修正/一键复制/一键重命名”会按当前可操作数据动态显示。

## 注意事项

- 涉及覆盖原图与重命名时，需要目标目录写权限。
- 若拖拽来自受保护目录，应用会提示授权目录访问。
- 首次替换 AppIcon 后若未刷新，可在 Xcode 执行 `Clean Build Folder`。

## License

仅供内部使用
