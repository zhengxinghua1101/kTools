//
//  ContentView.swift
//  bluetoothTool
//
//  Created by zxh on 2026/3/2.
//

import SwiftUI
import Vision
import UniformTypeIdentifiers
import AppKit

struct ContentView: View {
    @State private var ocrItems: [OCRItem] = []
    @State private var ocrStatus: String = "拖拽图片到下方区域，可多张一起"
    @State private var writePermissionSummary: String?
    @State private var grantedFolderBookmarks: [String: Data] = [:]
    @State private var previewItem: OCRItem?
    @State private var copiedItemID: UUID?
    @State private var previewScale: CGFloat = 1.0
    @State private var previewBaseScale: CGFloat = 1.0
    @State private var previewOffset: CGSize = .zero
    @State private var previewBaseOffset: CGSize = .zero

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("立项编码识别")
                .font(.title2).bold()
            // Text("将图片拖拽到下方区域，自动 OCR 提取编码。支持常见图片格式（PNG/JPG 等）。")
            //     .font(.footnote)
            //     .foregroundStyle(.secondary)
            ZStack {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [6]))
                    .foregroundStyle(.secondary)
                VStack(spacing: 12) {
                    Image(systemName: "tray.and.arrow.down")
                        .font(.system(size: 28))
                    Text("拖拽一张或多张图片到此处")
                        .font(.callout)
                    Text(ocrStatus)
                        .font(.footnote)
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                        .lineLimit(2)
                        .truncationMode(.tail)
                }
                .padding()
            }
            .frame(maxWidth: .infinity)
            .frame(height: 200)
            .onDrop(of: [UTType.image.identifier], isTargeted: nil) { providers in
                handleImageDrop(providers: providers)
            }

            if !ocrItems.isEmpty {
                List(ocrItems) { item in
                    HStack(alignment: .center, spacing: 12) {
                        Button {
                            previewItem = item
                        } label: {
                            Image(nsImage: item.previewImage)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 240, height: 120)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(.secondary.opacity(0.3)))
                        }
                        .buttonStyle(.plain)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.originalName)
                                .font(.subheadline)
                                .lineLimit(1)
                            Text(item.code)
                                .font(.headline)
                        }
                        Spacer()
                        VStack(spacing: 8) {
                            Button(copiedItemID == item.id ? "已复制" : "复制") {
                                copyCode(for: item)
                            }
                            .disabled(item.code.lowercased().hasPrefix("未"))

                            Button("重命名") {
                                if let index = ocrItems.firstIndex(where: { $0.id == item.id }) {
                                    renameItem(at: index)
                                }
                            }
                            .disabled(item.fileURL == nil || item.code.lowercased().hasPrefix("未"))
                        }
                    }
                    .padding(.vertical, 4)
                }
                .frame(minHeight: 200)

                if ocrItems.count > 1 {
                    HStack {
                        Spacer()
                        Button("一键复制") {
                            copyAllCodes()
                        }
                        .disabled(ocrItems.allSatisfy { $0.code.lowercased().hasPrefix("未") })

                        Button("一键重命名") {
                            renameAllItems()
                        }
                    }
                }
            }
            Spacer()
        }
        .padding()
        .overlay {
            if let item = previewItem {
                GeometryReader { rootProxy in
                    let modalWidth = max(520, rootProxy.size.width * 0.75)
                    let modalHeight = max(420, rootProxy.size.height * 0.75)

                    ZStack {
                        Color.black.opacity(0.35)
                            .ignoresSafeArea()
                            .onTapGesture {
                                closePreview()
                            }

                        VStack(alignment: .leading, spacing: 10) {
                            Text(item.originalName)
                                .font(.headline)
                                .lineLimit(1)

                            GeometryReader { proxy in
                                Image(nsImage: item.image)
                                    .resizable()
                                    .scaledToFit()
                                    .scaleEffect(previewScale)
                                    .offset(previewOffset)
                                    .frame(width: proxy.size.width, height: proxy.size.height)
                                    .contentShape(Rectangle())
                                    .onTapGesture(count: 2) {
                                        withAnimation(.easeInOut(duration: 0.18)) {
                                            if previewScale > 1.01 {
                                                previewScale = 1.0
                                                previewBaseScale = 1.0
                                                previewOffset = .zero
                                                previewBaseOffset = .zero
                                            } else {
                                                previewScale = 2.0
                                                previewBaseScale = 2.0
                                            }
                                        }
                                    }
                                    .gesture(
                                        DragGesture()
                                            .onChanged { value in
                                                previewOffset = CGSize(
                                                    width: previewBaseOffset.width + value.translation.width,
                                                    height: previewBaseOffset.height + value.translation.height
                                                )
                                            }
                                            .onEnded { _ in
                                                previewBaseOffset = previewOffset
                                            }
                                    )
                                    .simultaneousGesture(
                                        MagnificationGesture()
                                            .onChanged { value in
                                                let next = previewBaseScale * value
                                                previewScale = min(max(next, 1.0), 8.0)
                                            }
                                            .onEnded { _ in
                                                previewBaseScale = previewScale
                                            }
                                    )
                                    .onTapGesture { }
                            }

                            HStack {
                                Text("缩放: \(Int(previewScale * 100))%")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Button("重置") {
                                    previewScale = 1.0
                                    previewBaseScale = 1.0
                                    previewOffset = .zero
                                    previewBaseOffset = .zero
                                }
                                Button("关闭") {
                                    closePreview()
                                }
                            }
                        }
                        .padding()
                        .frame(width: modalWidth, height: modalHeight)
                        .background(.background)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .shadow(radius: 10)
                        .onTapGesture { }
                    }
                }
            }
        }
    }

    private func closePreview() {
        previewItem = nil
        previewScale = 1.0
        previewBaseScale = 1.0
        previewOffset = .zero
        previewBaseOffset = .zero
    }

    private func handleImageDrop(providers: [NSItemProvider]) -> Bool {
        let valid = providers.filter { $0.hasItemConformingToTypeIdentifier(UTType.image.identifier) }
        guard !valid.isEmpty else { return false }
        ocrStatus = "识别中…"
        valid.forEach { processProvider($0) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            refreshWritePermissionSummary()
        }
        return true
    }

    private func processProvider(_ provider: NSItemProvider) {
        provider.loadInPlaceFileRepresentation(forTypeIdentifier: UTType.image.identifier) { url, inPlace, error in
            if let error = error {
                DispatchQueue.main.async { self.ocrStatus = "读取图片失败: \(error.localizedDescription)" }
                return
            }
            guard let sourceURL = url else {
                DispatchQueue.main.async { self.ocrStatus = "读取图片失败：未获取到文件" }
                return
            }

            let normalizedSourceURL = sourceURL.standardizedFileURL
            let fm = FileManager.default
            let securityBookmark = try? normalizedSourceURL.bookmarkData(options: [.withSecurityScope], includingResourceValuesForKeys: nil, relativeTo: nil)
            var workingURL = normalizedSourceURL
            if !inPlace {
                let tmp = fm.temporaryDirectory.appendingPathComponent(normalizedSourceURL.lastPathComponent)
                do {
                    if fm.fileExists(atPath: tmp.path) { try fm.removeItem(at: tmp) }
                    try fm.copyItem(at: normalizedSourceURL, to: tmp)
                    workingURL = tmp
                } catch {
                    DispatchQueue.main.async { self.ocrStatus = "保存临时文件失败: \(error.localizedDescription)" }
                    return
                }
            }

            guard let data = try? Data(contentsOf: workingURL),
                  let cgImageSource = CGImageSourceCreateWithData(data as CFData, nil),
                  let cgImage = CGImageSourceCreateImageAtIndex(cgImageSource, 0, nil) else {
                DispatchQueue.main.async { self.ocrStatus = "无法解析图片" }
                return
            }
            let nsImage = NSImage(cgImage: cgImage, size: .zero)

            let originalName = normalizedSourceURL.lastPathComponent
            self.recognizeText(from: cgImage, withImage: nsImage, originalURL: normalizedSourceURL, securityBookmark: securityBookmark, originalName: originalName)
        }
    }

    private func recognizeText(from cgImage: CGImage, withImage image: NSImage, originalURL: URL?, securityBookmark: Data?, originalName: String) {
        let request = VNRecognizeTextRequest { request, error in
            if let error = error {
                DispatchQueue.main.async { self.ocrStatus = "识别失败: \(error.localizedDescription)" }
                return
            }
            let results = (request.results as? [VNRecognizedTextObservation]) ?? []
            let lines = results.compactMap { $0.topCandidates(1).first?.string }
            let text = lines.joined(separator: "\n")
            DispatchQueue.main.async {
                if let code = self.extractProjectCode(from: text) {
                    self.appendOCRItem(image: image, code: code, url: originalURL, securityBookmark: securityBookmark, name: originalName)
                    self.ocrStatus = "识别完成"
                } else {
                    let fallback = text.isEmpty ? "未识别到文本" : "未找到 DOC-MP-xxxxx 模式\n\n原始识别:\n" + text
                    self.appendOCRItem(image: image, code: fallback, url: originalURL, securityBookmark: securityBookmark, name: originalName)
                    self.ocrStatus = "部分图片未匹配到编码"
                }
            }
        }
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["en-US", "zh-Hans"]
        request.usesLanguageCorrection = true
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                try handler.perform([request])
            } catch {
                DispatchQueue.main.async { self.ocrStatus = "识别失败: \(error.localizedDescription)" }
            }
        }
    }

    private func extractProjectCode(from text: String) -> String? {
        let normalized = text
            .uppercased()
            .replacingOccurrences(of: "–", with: "-")
            .replacingOccurrences(of: "—", with: "-")
            .replacingOccurrences(of: "\u{00A0}", with: " ")
            .replacingOccurrences(of: "  ", with: " ")

        let pattern = "DOC[-\\u{00A0}\\s]?MP[-\\u{00A0}\\s]?(\\d{3,})"
        if let regex = try? NSRegularExpression(pattern: pattern, options: []) {
            let range = NSRange(location: 0, length: (normalized as NSString).length)
            if let match = regex.firstMatch(in: normalized, options: [], range: range) {
                let digitsRange = match.range(at: 1)
                if digitsRange.location != NSNotFound {
                    let digits = (normalized as NSString).substring(with: digitsRange)
                    return "DOC-MP-\(digits)"
                }
            }
        }

        let tight = normalized.replacingOccurrences(of: "[^A-Z0-9]", with: "", options: .regularExpression)
        if let range = tight.range(of: "DOCMP"), range.upperBound < tight.endIndex {
            let digits = String(tight[range.upperBound...]).trimmingCharacters(in: CharacterSet.letters)
            if let firstDigits = digits.prefix(while: { $0.isNumber }).nonEmpty {
                return "DOC-MP-\(firstDigits)"
            }
        }

        return nil
    }

    private func appendOCRItem(image: NSImage, code: String, url: URL?, securityBookmark: Data?, name: String) {
        let preview = makePreview(from: image)
        let item = OCRItem(image: image, previewImage: preview, code: code, fileURL: url, securityBookmark: securityBookmark, originalName: name)
        ocrItems.append(item)
        refreshWritePermissionSummary()
    }

    private func makePreview(from image: NSImage) -> NSImage {
        guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return image }
        let width = CGFloat(cgImage.width)
        let height = CGFloat(cgImage.height)
        let cropWidth = width / 3.2
        let xOffset = width * (1.0 - 1.0/4.8 - 1.0/7.0)
        let cropRect = CGRect(x: max(0, xOffset), y: 0, width: cropWidth, height: height / 10.0)
        if let cropped = cgImage.cropping(to: cropRect) {
            return NSImage(cgImage: cropped, size: NSSize(width: cropRect.width, height: cropRect.height))
        }
        return image
    }

    private func copyCode(for item: OCRItem) {
        let code = item.code
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(code, forType: .string)
        copiedItemID = item.id
        ocrStatus = "已复制编号：\(code)"
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            if copiedItemID == item.id {
                copiedItemID = nil
            }
        }
    }

    private func copyAllCodes() {
        let codes = ocrItems
            .map { $0.code }
            .filter { !$0.lowercased().hasPrefix("未") }

        guard !codes.isEmpty else {
            ocrStatus = "没有可复制的编号"
            return
        }

        let text = codes.joined(separator: "\n")
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        ocrStatus = "已一键复制 \(codes.count) 个编号"
    }

    private func renameItem(at index: Int) {
        guard ocrItems.indices.contains(index) else { return }
        let item = ocrItems[index]
        if !hasWritePermission(for: item) {
            let granted = requestWritePermission(for: item)
            guard granted, hasWritePermission(for: item) else {
                ocrStatus = "重命名失败：当前文件所在目录无写权限"
                refreshWritePermissionSummary()
                return
            }
        }
        do {
            let updated = try renameAndReturnUpdatedItem(item)
            ocrItems[index] = updated
            ocrStatus = "已重命名为 \(updated.originalName)"
            refreshWritePermissionSummary()
        } catch {
            ocrStatus = "重命名失败: \(error.localizedDescription)"
        }
    }

    private func renameAllItems() {
        var successCount = 0
        var failCount = 0

        for index in ocrItems.indices {
            let item = ocrItems[index]
            guard item.fileURL != nil, !item.code.lowercased().hasPrefix("未") else {
                failCount += 1
                continue
            }
            if !hasWritePermission(for: item) {
                _ = requestWritePermission(for: item)
            }
            guard hasWritePermission(for: item) else {
                failCount += 1
                continue
            }
            do {
                let updated = try renameAndReturnUpdatedItem(item)
                ocrItems[index] = updated
                successCount += 1
            } catch {
                failCount += 1
            }
        }

        ocrStatus = "一键重命名完成：成功 \(successCount) 个，失败 \(failCount) 个"
        refreshWritePermissionSummary()
    }

    private func refreshWritePermissionSummary() {
        let candidates = ocrItems.filter { $0.fileURL != nil }
        guard !candidates.isEmpty else {
            writePermissionSummary = nil
            return
        }

        let noPermissionCount = candidates.filter { !hasWritePermission(for: $0) }.count
        if noPermissionCount == 0 {
            writePermissionSummary = "写权限检查：已通过"
        } else {
            writePermissionSummary = "写权限检查：\(noPermissionCount) 个文件目录不可写，重命名会失败"
        }
    }

    private func hasWritePermission(for item: OCRItem) -> Bool {
        guard let fallbackURL = item.fileURL else { return false }

        var securedURL = fallbackURL
        var stale = false
        if let bookmark = item.securityBookmark,
           let resolved = try? URL(resolvingBookmarkData: bookmark, options: [.withSecurityScope], relativeTo: nil, bookmarkDataIsStale: &stale) {
            securedURL = resolved
        }

        let didAccess = securedURL.startAccessingSecurityScopedResource()

        let folder = securedURL.deletingLastPathComponent()
        var didFolderAccess = false
        if let bookmark = matchedFolderBookmark(for: folder) {
            var folderStale = false
            if let folderURL = try? URL(resolvingBookmarkData: bookmark, options: [.withSecurityScope], relativeTo: nil, bookmarkDataIsStale: &folderStale) {
                didFolderAccess = folderURL.startAccessingSecurityScopedResource()
            }
        }

        defer {
            if didAccess {
                securedURL.stopAccessingSecurityScopedResource()
            }
            if didFolderAccess {
                folder.stopAccessingSecurityScopedResource()
            }
        }

        let probeURL = folder.appendingPathComponent(".write_probe_\(UUID().uuidString)")
        do {
            try Data("ok".utf8).write(to: probeURL, options: .atomic)
            try? FileManager.default.removeItem(at: probeURL)
            return true
        } catch {
            return false
        }
    }

    private func matchedFolderBookmark(for folder: URL) -> Data? {
        let folderPath = folder.standardizedFileURL.path
        let keys = grantedFolderBookmarks.keys.sorted { $0.count > $1.count }
        for key in keys where folderPath.hasPrefix(key) {
            return grantedFolderBookmarks[key]
        }
        return nil
    }

    @discardableResult
    private func requestWritePermission(for item: OCRItem) -> Bool {
        guard let fileURL = item.fileURL else { return false }
        let folder = fileURL.deletingLastPathComponent().standardizedFileURL

        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = false
        panel.directoryURL = folder
        panel.prompt = "授权"
        panel.message = "请选择要授权写入的目录（建议选择当前图片所在目录）"

        guard panel.runModal() == .OK, let selectedURL = panel.url?.standardizedFileURL else {
            return false
        }

        if let bookmark = try? selectedURL.bookmarkData(options: [.withSecurityScope], includingResourceValuesForKeys: nil, relativeTo: nil) {
            grantedFolderBookmarks[selectedURL.path] = bookmark
        }

        refreshWritePermissionSummary()
        return true
    }

    private func renameAndReturnUpdatedItem(_ item: OCRItem) throws -> OCRItem {
        guard let fallbackURL = item.fileURL else {
            throw NSError(domain: "Rename", code: 1, userInfo: [NSLocalizedDescriptionKey: "未获取到源文件路径"])
        }

        var securedURL = fallbackURL
        var stale = false
        if let bookmark = item.securityBookmark,
           let resolved = try? URL(resolvingBookmarkData: bookmark, options: [.withSecurityScope], relativeTo: nil, bookmarkDataIsStale: &stale) {
            securedURL = resolved
        }

        let didAccess = securedURL.startAccessingSecurityScopedResource()
        defer {
            if didAccess {
                securedURL.stopAccessingSecurityScopedResource()
            }
        }

        let ext = securedURL.pathExtension
        let newName = ext.isEmpty ? item.code : "\(item.code).\(ext)"
        let newURL = securedURL.deletingLastPathComponent().appendingPathComponent(newName)

        if securedURL.standardizedFileURL == newURL.standardizedFileURL {
            return OCRItem(image: item.image, previewImage: item.previewImage, code: item.code, fileURL: securedURL, securityBookmark: item.securityBookmark, originalName: newName)
        }

        let fm = FileManager.default
        if fm.fileExists(atPath: newURL.path) {
            try fm.removeItem(at: newURL)
        }
        try fm.moveItem(at: securedURL, to: newURL)

        let refreshedBookmark = try? newURL.bookmarkData(options: [.withSecurityScope], includingResourceValuesForKeys: nil, relativeTo: nil)
        return OCRItem(image: item.image, previewImage: item.previewImage, code: item.code, fileURL: newURL, securityBookmark: refreshedBookmark ?? item.securityBookmark, originalName: newName)
    }
}

private extension Substring {
    var nonEmpty: String? { self.isEmpty ? nil : String(self) }
}

private struct OCRItem: Identifiable {
    let id = UUID()
    let image: NSImage
    let previewImage: NSImage
    let code: String
    let fileURL: URL?
    let securityBookmark: Data?
    let originalName: String
}

#Preview {
    ContentView()
}
