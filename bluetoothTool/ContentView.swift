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
import CoreImage

struct ContentView: View {
    private let ciContext = CIContext(options: nil)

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
            Text("麒盛-工具箱")
                .font(.title2).bold()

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
                List(Array(ocrItems.enumerated()), id: \.element.id) { index, item in
                    HStack(alignment: .center, spacing: 12) {
                        Text("\(index + 1)")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .frame(width: 28, alignment: .leading)

                        Image(nsImage: item.focusImage)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 120, height: 160)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(.secondary.opacity(0.3)))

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

                            if item.needsFix {
                                Button("修正") {
                                    if let index = ocrItems.firstIndex(where: { $0.id == item.id }) {
                                        fixItem(at: index)
                                    }
                                }
                                .disabled(item.fileURL == nil)
                            }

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
            }

            Spacer(minLength: 0)

            if shouldShowBatchButtons {
                Divider()
                HStack {
                    Button {
                        clearAllData()
                    } label: {
                        Label("Clear", systemImage: "trash")
                    }
                    .help("清空当前数据")

                    Spacer()
                    if showBatchFixButton {
                        Button("一键修正") {
                            fixAllItems()
                        }
                        .disabled(!canBatchFix)
                    }

                    if showBatchCopyButton {
                        Button("一键复制") {
                            copyAllCodes()
                        }
                        .disabled(!canBatchCopy)
                    }

                    if showBatchRenameButton {
                        Button("一键重命名") {
                            renameAllItems()
                        }
                        .disabled(!canBatchRename)
                    }
                }
                .padding(.top, 12)
            }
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

    private var shouldShowBatchButtons: Bool {
        !ocrItems.isEmpty
    }

    private var showBatchFixButton: Bool {
        ocrItems.contains { $0.needsFix }
    }

    private var showBatchCopyButton: Bool {
        ocrItems.contains { !$0.code.lowercased().hasPrefix("未") }
    }

    private var showBatchRenameButton: Bool {
        ocrItems.contains { $0.fileURL != nil && !$0.code.lowercased().hasPrefix("未") }
    }

    private var canBatchFix: Bool {
        ocrItems.contains { $0.needsFix && $0.fileURL != nil }
    }

    private var canBatchCopy: Bool {
        ocrItems.contains { !$0.code.lowercased().hasPrefix("未") }
    }

    private var canBatchRename: Bool {
        ocrItems.contains { $0.fileURL != nil && !$0.code.lowercased().hasPrefix("未") }
    }

    private func clearAllData() {
        ocrItems.removeAll()
        ocrStatus = "拖拽图片到下方区域，可多张一起"
        writePermissionSummary = nil
        grantedFolderBookmarks.removeAll()
        copiedItemID = nil
        closePreview()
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
            let orientation = self.readImageOrientation(from: cgImageSource)
            let correctedCGImage = self.correctedCGImage(from: cgImage, orientation: orientation) ?? cgImage
            let nsImage = NSImage(cgImage: correctedCGImage, size: .zero)
            let needsFix = self.needsOrientationFix(cgImage: cgImage, metadataOrientation: orientation)

            let originalName = normalizedSourceURL.lastPathComponent
            self.recognizeText(from: cgImage, orientation: orientation, withImage: nsImage, originalURL: normalizedSourceURL, securityBookmark: securityBookmark, originalName: originalName, needsFix: needsFix)
        }
    }

    private func recognizeText(from cgImage: CGImage, orientation: CGImagePropertyOrientation, withImage image: NSImage, originalURL: URL?, securityBookmark: Data?, originalName: String, needsFix: Bool) {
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
                    self.appendOCRItem(image: image, code: code, url: originalURL, securityBookmark: securityBookmark, name: originalName, needsFix: needsFix)
                    self.ocrStatus = "识别完成"
                } else {
                    let fallback = text.isEmpty ? "未识别到文本" : "未找到 DOC-MP-xxxxx 模式\n\n原始识别:\n" + text
                    self.appendOCRItem(image: image, code: fallback, url: originalURL, securityBookmark: securityBookmark, name: originalName, needsFix: needsFix)
                    self.ocrStatus = "部分图片未匹配到编码"
                }
            }
        }
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["en-US", "zh-Hans"]
        request.usesLanguageCorrection = true
        let handler = VNImageRequestHandler(cgImage: cgImage, orientation: orientation, options: [:])
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                try handler.perform([request])
            } catch {
                DispatchQueue.main.async { self.ocrStatus = "识别失败: \(error.localizedDescription)" }
            }
        }
    }

    private func readImageOrientation(from source: CGImageSource) -> CGImagePropertyOrientation {
        guard let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else {
            return .up
        }

        if let orientation = parseOrientationValue(properties[kCGImagePropertyOrientation]) {
            return orientation
        }

        if let tiff = properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any],
           let orientation = parseOrientationValue(tiff[kCGImagePropertyTIFFOrientation]) {
            return orientation
        }

        return .up
    }

    private func parseOrientationValue(_ value: Any?) -> CGImagePropertyOrientation? {
        if let number = value as? NSNumber,
           let orientation = CGImagePropertyOrientation(rawValue: UInt32(number.intValue)) {
            return orientation
        }

        if let intValue = value as? Int,
           let orientation = CGImagePropertyOrientation(rawValue: UInt32(intValue)) {
            return orientation
        }

        if let uintValue = value as? UInt32,
           let orientation = CGImagePropertyOrientation(rawValue: uintValue) {
            return orientation
        }

        return nil
    }

    private func correctedCGImage(from cgImage: CGImage, orientation: CGImagePropertyOrientation) -> CGImage? {
        guard orientation != .up else { return cgImage }
        let ciImage = CIImage(cgImage: cgImage).oriented(orientation)
        return ciContext.createCGImage(ciImage, from: ciImage.extent)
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

    private func appendOCRItem(image: NSImage, code: String, url: URL?, securityBookmark: Data?, name: String, needsFix: Bool) {
        let preview = makePreview(from: image)
        let focus = makeFocusPreview(from: image)
        let item = OCRItem(image: image, previewImage: preview, focusImage: focus, code: code, fileURL: url, securityBookmark: securityBookmark, originalName: name, needsFix: needsFix)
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

    private func makeFocusPreview(from image: NSImage) -> NSImage {
        guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return image }
        let width = CGFloat(cgImage.width)
        let height = CGFloat(cgImage.height)

        let cropRect = CGRect(
            x: width * 2.0 / 4.0,
            y: height * 11.0 / 20.0,
            width: width * 1.0 / 5.0,
            height: height * 9.0 / 20.0
        )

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

    private func fixItem(at index: Int) {
        guard ocrItems.indices.contains(index) else { return }
        let item = ocrItems[index]
        guard item.fileURL != nil else {
            ocrStatus = "修正失败：未获取到源文件路径"
            return
        }

        if !hasWritePermission(for: item) {
            let granted = requestWritePermission(for: item)
            guard granted, hasWritePermission(for: item) else {
                ocrStatus = "修正失败：当前文件所在目录无写权限"
                refreshWritePermissionSummary()
                return
            }
        }

        let securedURL = resolvedSecurityScopedURL(for: item)
        let didAccess = securedURL.startAccessingSecurityScopedResource()
        defer {
            if didAccess {
                securedURL.stopAccessingSecurityScopedResource()
            }
        }

        do {
            let result = try normalizeImageOrientationIfNeeded(at: securedURL)
            switch result {
            case .updated:
                let refreshed = refreshedItemAfterFix(from: item)
                ocrItems[index] = refreshed
                ocrStatus = "已修正并覆盖原图：\(item.originalName)"
            case .noChange:
                var unchanged = item
                unchanged.needsFix = false
                ocrItems[index] = unchanged
                ocrStatus = "图片方向已正常，无需修正：\(item.originalName)"
            }
            refreshWritePermissionSummary()
        } catch {
            ocrStatus = "修正失败: \(error.localizedDescription)"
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

    private func fixAllItems() {
        var successCount = 0
        var failCount = 0
        var skippedCount = 0

        for index in ocrItems.indices {
            let item = ocrItems[index]
            guard item.needsFix else {
                skippedCount += 1
                continue
            }

            guard item.fileURL != nil else {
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

            let securedURL = resolvedSecurityScopedURL(for: item)
            let didAccess = securedURL.startAccessingSecurityScopedResource()
            do {
                let result = try normalizeImageOrientationIfNeeded(at: securedURL)
                switch result {
                case .updated:
                    ocrItems[index] = refreshedItemAfterFix(from: item)
                    successCount += 1
                case .noChange:
                    var unchanged = item
                    unchanged.needsFix = false
                    ocrItems[index] = unchanged
                    skippedCount += 1
                }
            } catch {
                failCount += 1
            }

            if didAccess {
                securedURL.stopAccessingSecurityScopedResource()
            }
        }

        ocrStatus = "一键修正完成：已修正 \(successCount) 个，无需修正 \(skippedCount) 个，失败 \(failCount) 个"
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

        let securedURL = resolvedSecurityScopedURL(for: item)

        let didAccess = securedURL.startAccessingSecurityScopedResource()

        let folder = securedURL.deletingLastPathComponent()
        var didFolderAccess = false
        var securedFolderURL: URL?
        if let bookmark = matchedFolderBookmark(for: folder) {
            var folderStale = false
            if let folderURL = try? URL(resolvingBookmarkData: bookmark, options: [.withSecurityScope], relativeTo: nil, bookmarkDataIsStale: &folderStale) {
                didFolderAccess = folderURL.startAccessingSecurityScopedResource()
                securedFolderURL = folderURL
            }
        }

        defer {
            if didAccess {
                securedURL.stopAccessingSecurityScopedResource()
            }
            if didFolderAccess, let securedFolderURL {
                securedFolderURL.stopAccessingSecurityScopedResource()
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

        let normalizeResult = try normalizeImageOrientationIfNeeded(at: securedURL)
        let needsFixAfterNormalize: Bool
        switch normalizeResult {
        case .updated:
            needsFixAfterNormalize = false
        case .noChange:
            needsFixAfterNormalize = item.needsFix
        }

        let ext = securedURL.pathExtension
        let newName = ext.isEmpty ? item.code : "\(item.code).\(ext)"
        let newURL = securedURL.deletingLastPathComponent().appendingPathComponent(newName)

        if securedURL.standardizedFileURL == newURL.standardizedFileURL {
            return OCRItem(image: item.image, previewImage: item.previewImage, focusImage: item.focusImage, code: item.code, fileURL: securedURL, securityBookmark: item.securityBookmark, originalName: newName, needsFix: needsFixAfterNormalize)
        }

        let fm = FileManager.default
        if fm.fileExists(atPath: newURL.path) {
            try fm.removeItem(at: newURL)
        }
        try fm.moveItem(at: securedURL, to: newURL)

        let refreshedBookmark = try? newURL.bookmarkData(options: [.withSecurityScope], includingResourceValuesForKeys: nil, relativeTo: nil)
        return OCRItem(image: item.image, previewImage: item.previewImage, focusImage: item.focusImage, code: item.code, fileURL: newURL, securityBookmark: refreshedBookmark ?? item.securityBookmark, originalName: newName, needsFix: needsFixAfterNormalize)
    }

    private func normalizeImageOrientationIfNeeded(at fileURL: URL) throws -> OrientationFixResult {
        var updated = false

        for _ in 0..<2 {
            let data = try Data(contentsOf: fileURL)
            guard let source = CGImageSourceCreateWithData(data as CFData, nil),
                  let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
                throw NSError(domain: "FixImage", code: 1, userInfo: [NSLocalizedDescriptionKey: "无法读取图片数据"])
            }

            let metadataOrientation = readImageOrientation(from: source)
            let targetOrientation: CGImagePropertyOrientation = metadataOrientation != .up
                ? metadataOrientation
                : bestOrientedImageByOCR(from: cgImage)

            guard targetOrientation != .up else {
                return updated ? .updated : .noChange
            }

            guard let corrected = correctedCGImage(from: cgImage, orientation: targetOrientation) else {
                throw NSError(domain: "FixImage", code: 2, userInfo: [NSLocalizedDescriptionKey: "图片方向修正失败"])
            }

            let destinationType = CGImageSourceGetType(source) ?? UTType.jpeg.identifier as CFString
            let output = NSMutableData()
            guard let destination = CGImageDestinationCreateWithData(output, destinationType, 1, nil) else {
                throw NSError(domain: "FixImage", code: 3, userInfo: [NSLocalizedDescriptionKey: "不支持当前图片格式写回"])
            }

            var properties = (CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]) ?? [:]
            properties[kCGImagePropertyOrientation] = 1
            CGImageDestinationAddImage(destination, corrected, properties as CFDictionary)
            guard CGImageDestinationFinalize(destination) else {
                throw NSError(domain: "FixImage", code: 4, userInfo: [NSLocalizedDescriptionKey: "写回修正图片失败"])
            }

            try output.write(to: fileURL, options: .atomic)
            updated = true
        }

        return updated ? .updated : .noChange
    }

    private func resolvedSecurityScopedURL(for item: OCRItem) -> URL {
        guard let fallbackURL = item.fileURL else { return URL(fileURLWithPath: "") }
        var stale = false
        if let bookmark = item.securityBookmark,
           let resolved = try? URL(resolvingBookmarkData: bookmark, options: [.withSecurityScope], relativeTo: nil, bookmarkDataIsStale: &stale) {
            return resolved
        }
        return fallbackURL
    }

    private func bestOrientedImageByOCR(from cgImage: CGImage) -> CGImagePropertyOrientation {
        let candidates: [CGImagePropertyOrientation] = [.up, .right, .left, .down]
        var best: CGImagePropertyOrientation = .up
        var bestScore = Double.leastNormalMagnitude
        for candidate in candidates {
            guard let candidateImage = correctedCGImage(from: cgImage, orientation: candidate) else { continue }
            let score = ocrReadabilityScore(for: candidateImage)
            if score > bestScore {
                bestScore = score
                best = candidate
            }
        }
        return best
    }

    private func needsOrientationFix(cgImage: CGImage, metadataOrientation: CGImagePropertyOrientation) -> Bool {
        if metadataOrientation != .up {
            return true
        }
        return bestOrientedImageByOCR(from: cgImage) != .up
    }

    private func refreshedItemAfterFix(from item: OCRItem) -> OCRItem {
        guard let fileURL = item.fileURL,
              let data = try? Data(contentsOf: fileURL),
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            var fallback = item
            fallback.needsFix = false
            return fallback
        }

        let orientation = readImageOrientation(from: source)
        let correctedCGImage = correctedCGImage(from: cgImage, orientation: orientation) ?? cgImage
        let image = NSImage(cgImage: correctedCGImage, size: .zero)
        let preview = makePreview(from: image)
        let focus = makeFocusPreview(from: image)
        return OCRItem(image: image, previewImage: preview, focusImage: focus, code: item.code, fileURL: item.fileURL, securityBookmark: item.securityBookmark, originalName: item.originalName, needsFix: false)
    }

    private func ocrReadabilityScore(for cgImage: CGImage) -> Double {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["en-US", "zh-Hans"]
        request.usesLanguageCorrection = true

        let handler = VNImageRequestHandler(cgImage: cgImage, orientation: .up, options: [:])
        do {
            try handler.perform([request])
        } catch {
            return -1
        }

        let observations = (request.results as? [VNRecognizedTextObservation]) ?? []
        if observations.isEmpty {
            return 0
        }

        var confidenceSum: Double = 0
        var text = ""
        for observation in observations {
            if let top = observation.topCandidates(1).first {
                confidenceSum += Double(top.confidence)
                text += top.string + "\n"
            }
        }

        let alnumCount = text.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }.count
        let base = confidenceSum + Double(min(alnumCount, 300)) * 0.02
        if extractProjectCode(from: text) != nil {
            return base + 500
        }
        return base
    }
}

private extension Substring {
    var nonEmpty: String? { self.isEmpty ? nil : String(self) }
}

private enum OrientationFixResult {
    case updated
    case noChange
}

private struct OCRItem: Identifiable {
    let id = UUID()
    let image: NSImage
    let previewImage: NSImage
    let focusImage: NSImage
    let code: String
    let fileURL: URL?
    let securityBookmark: Data?
    let originalName: String
    var needsFix: Bool
}

#Preview {
    ContentView()
}
