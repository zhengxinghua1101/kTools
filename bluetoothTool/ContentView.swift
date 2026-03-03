//
//  ContentView.swift
//  bluetoothTool
//
//  Created by zxh on 2026/3/2.
//

import SwiftUI
import Vision
import UniformTypeIdentifiers

struct ContentView: View {
    @State private var ocrItems: [OCRItem] = []
    @State private var ocrStatus: String = "拖拽图片到下方区域，可多张一起"

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("立项编码识别")
                .font(.title2).bold()
            Text("将图片拖拽到下方区域，自动 OCR 提取编码。支持常见图片格式（PNG/JPG 等）。")
                .font(.footnote)
                .foregroundStyle(.secondary)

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
                }
                .padding()
            }
            .frame(maxWidth: .infinity, minHeight: 140)
            .onDrop(of: [UTType.image.identifier], isTargeted: nil) { providers in
                handleImageDrop(providers: providers)
            }

            if !ocrItems.isEmpty {
                List(ocrItems) { item in
                    HStack(alignment: .center, spacing: 12) {
                        Image(nsImage: item.previewImage)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 240, height: 120)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(.secondary.opacity(0.3)))
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.originalName)
                                .font(.subheadline)
                                .lineLimit(1)
                            Text(item.code)
                                .font(.headline)
                        }
                        Spacer()
                        Button("重命名") {
                            renameItem(item)
                        }
                        .disabled(item.fileURL == nil || item.code.lowercased().hasPrefix("未"))
                    }
                    .padding(.vertical, 4)
                }
                .frame(minHeight: 200)
            }
            Spacer()
        }
        .padding()
    }

    private func handleImageDrop(providers: [NSItemProvider]) -> Bool {
        let valid = providers.filter { $0.hasItemConformingToTypeIdentifier(UTType.image.identifier) }
        guard !valid.isEmpty else { return false }
        ocrStatus = "识别中…"
        valid.forEach { processProvider($0) }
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

            let fm = FileManager.default
            var workingURL = sourceURL
            if !inPlace {
                let tmp = fm.temporaryDirectory.appendingPathComponent(sourceURL.lastPathComponent)
                do {
                    if fm.fileExists(atPath: tmp.path) { try fm.removeItem(at: tmp) }
                    try fm.copyItem(at: sourceURL, to: tmp)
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

            let originalName = sourceURL.lastPathComponent
            self.recognizeText(from: cgImage, withImage: nsImage, originalURL: workingURL, originalName: originalName)
        }
    }

    private func recognizeText(from cgImage: CGImage, withImage image: NSImage, originalURL: URL?, originalName: String) {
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
                    self.appendOCRItem(image: image, code: code, url: originalURL, name: originalName)
                    self.ocrStatus = "识别完成"
                } else {
                    let fallback = text.isEmpty ? "未识别到文本" : "未找到 DOC-MP-xxxxx 模式\n\n原始识别:\n" + text
                    self.appendOCRItem(image: image, code: fallback, url: originalURL, name: originalName)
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

    private func appendOCRItem(image: NSImage, code: String, url: URL?, name: String) {
        let preview = makePreview(from: image)
        let item = OCRItem(image: image, previewImage: preview, code: code, fileURL: url, originalName: name)
        ocrItems.append(item)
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

    private func renameItem(_ item: OCRItem) {
        guard let url = item.fileURL else {
            ocrStatus = "无法重命名：未获取到源文件路径"
            return
        }
        let ext = url.pathExtension
        let newName = ext.isEmpty ? item.code : "\(item.code).\(ext)"
        let newURL = url.deletingLastPathComponent().appendingPathComponent(newName)
        let fm = FileManager.default
        do {
            if fm.fileExists(atPath: newURL.path) {
                try fm.removeItem(at: newURL)
            }
            try fm.moveItem(at: url, to: newURL)
            ocrStatus = "已重命名为 \(newName)"
        } catch {
            ocrStatus = "重命名失败: \(error.localizedDescription)"
        }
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
    let originalName: String
}

#Preview {
    ContentView()
}
