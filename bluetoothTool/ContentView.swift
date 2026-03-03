//
//  ContentView.swift
//  bluetoothTool
//
//  Created by zxh on 2026/3/2.
//

import SwiftUI
import Combine
import CoreBluetooth
import Vision
import UniformTypeIdentifiers

// BLE view model handling scan/connect/read/write
final class BluetoothViewModel: NSObject, ObservableObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    struct DiscoveredDevice: Identifiable, Hashable {
        let id = UUID()
        let peripheral: CBPeripheral
        let name: String
        let rssi: Int
    }

    @Published var devices: [DiscoveredDevice] = []
    @Published var bluetoothState: CBManagerState = .unknown
    @Published var isScanning = false
    @Published var connectedPeripheral: CBPeripheral?
    @Published var connectionState: String = "未连接"
    @Published var logs: [String] = []

    // Cache discovered characteristics by service UUID
    private var characteristics: [CBUUID: [CBCharacteristic]] = [:]
    private var centralManager: CBCentralManager!

    override init() {
        super.init()
        centralManager = CBCentralManager(delegate: self, queue: nil)
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        bluetoothState = central.state
        log("蓝牙状态: \(central.state.rawValue)")
        if central.state == .poweredOn {
            startScan()
        } else {
            stopScan()
        }
    }

    func startScan() {
        guard bluetoothState == .poweredOn else { return }
        isScanning = true
        devices.removeAll()
        centralManager.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
        log("开始扫描设备…")
    }

    func stopScan() {
        isScanning = false
        centralManager.stopScan()
        log("停止扫描")
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String : Any], rssi RSSI: NSNumber) {
        let name = peripheral.name ?? "未知设备"
        let item = DiscoveredDevice(peripheral: peripheral, name: name, rssi: RSSI.intValue)
        if let idx = devices.firstIndex(where: { $0.peripheral.identifier == peripheral.identifier }) {
            devices[idx] = item
        } else {
            devices.append(item)
        }
    }

    func connect(_ device: DiscoveredDevice) {
        stopScan()
        connectionState = "连接中…"
        connectedPeripheral = device.peripheral
        device.peripheral.delegate = self
        centralManager.connect(device.peripheral, options: nil)
        log("连接 \(device.name)…")
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        connectionState = "已连接"
        log("已连接: \(peripheral.name ?? peripheral.identifier.uuidString)")
        peripheral.discoverServices(nil)
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        connectionState = "连接失败"
        log("连接失败: \(error?.localizedDescription ?? "未知错误")")
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        connectionState = "未连接"
        connectedPeripheral = nil
        characteristics.removeAll()
        log("已断开: \(peripheral.name ?? peripheral.identifier.uuidString)")
    }

    func disconnect() {
        guard let peripheral = connectedPeripheral else { return }
        centralManager.cancelPeripheralConnection(peripheral)
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        if let error = error { log("发现服务失败: \(error.localizedDescription)"); return }
        peripheral.services?.forEach { svc in
            log("发现服务: \(svc.uuid.uuidString)")
            peripheral.discoverCharacteristics(nil, for: svc)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        if let error = error { log("发现特征失败: \(error.localizedDescription)"); return }
        characteristics[service.uuid] = service.characteristics ?? []
        log("服务 \(service.uuid.uuidString) 发现特征: \((service.characteristics ?? []).map { $0.uuid.uuidString }.joined(separator: ","))")
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        if let error = error { log("读取失败: \(error.localizedDescription)"); return }
        let data = characteristic.value ?? Data()
        log("读取 \(characteristic.uuid.uuidString): \(data.map { String(format: "%02X", $0) }.joined())")
    }

    func read(service: String, characteristic: String) {
        guard let peripheral = connectedPeripheral else { log("未连接设备"); return }
        let svcUUID: CBUUID = UUID(uuidString: service).map(CBUUID.init) ?? CBUUID(string: service)
        let charUUID: CBUUID = UUID(uuidString: characteristic).map(CBUUID.init) ?? CBUUID(string: characteristic)
        if let char = locateCharacteristic(service: svcUUID, characteristic: charUUID) {
            peripheral.readValue(for: char)
        } else {
            log("未找到匹配的服务/特征，先确保设备提供这些 UUID")
        }
    }

    func write(service: String, characteristic: String, hex: String) {
        guard let peripheral = connectedPeripheral else { log("未连接设备"); return }
        let svcUUID: CBUUID = UUID(uuidString: service).map(CBUUID.init) ?? CBUUID(string: service)
        let charUUID: CBUUID = UUID(uuidString: characteristic).map(CBUUID.init) ?? CBUUID(string: characteristic)
        guard let data = Data(hexString: hex) else {
            log("写入数据需要十六进制，例如 01A0FF")
            return
        }
        guard let char = locateCharacteristic(service: svcUUID, characteristic: charUUID) else {
            log("未找到匹配的服务/特征，先确保设备提供这些 UUID")
            return
        }
        let props = char.properties
        if props.contains(.write) {
            peripheral.writeValue(data, for: char, type: .withResponse)
            log("写入(响应) \(hex)")
        } else if props.contains(.writeWithoutResponse) {
            peripheral.writeValue(data, for: char, type: .withoutResponse)
            log("写入(无响应) \(hex)")
        } else {
            log("特征不支持写入")
        }
    }

    private func locateCharacteristic(service: CBUUID, characteristic: CBUUID) -> CBCharacteristic? {
        if let chars = characteristics[service], let found = chars.first(where: { $0.uuid == characteristic }) {
            return found
        }
        if let svc = connectedPeripheral?.services?.first(where: { $0.uuid == service }) {
            return svc.characteristics?.first(where: { $0.uuid == characteristic })
        }
        return nil
    }

    private func log(_ message: String) {
        DispatchQueue.main.async {
            self.logs.append("[\(DateFormatter.shortTime.string(from: Date()))] \(message)")
        }
    }
}

private extension UUID {
    var cbUUID: CBUUID { CBUUID(nsuuid: self) }
}

private extension Data {
    init?(hexString: String) {
        let cleaned = hexString.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "0x", with: "")
        guard cleaned.count % 2 == 0 else { return nil }
        var data = Data(capacity: cleaned.count / 2)
        var idx = cleaned.startIndex
        while idx < cleaned.endIndex {
            let next = cleaned.index(idx, offsetBy: 2)
            guard let byte = UInt8(cleaned[idx..<next], radix: 16) else { return nil }
            data.append(byte)
            idx = next
        }
        self = data
    }
}

private extension DateFormatter {
    static let shortTime: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()
}

struct ContentView: View {
    @StateObject private var vm = BluetoothViewModel()
    @State private var serviceUUID: String = ""
    @State private var characteristicUUID: String = ""
    @State private var writeHex: String = ""
    @State private var selection: SidebarSelection? = .projectCode
    @State private var ocrItems: [OCRItem] = []
    @State private var ocrStatus: String = "拖拽图片到下方区域，可多张一起"

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                NavigationLink(value: SidebarSelection.home) {
                    Label("首页", systemImage: "house")
                }
                NavigationLink(value: SidebarSelection.nearby) {
                    Label("附近蓝牙", systemImage: "dot.radiowaves.left.and.right")
                }
                NavigationLink(value: SidebarSelection.projectCode) {
                    Label("立项编码", systemImage: "doc.text.viewfinder")
                }
            }
            .navigationTitle("bluetoothTool")
        } detail: {
            switch selection ?? .home {
            case .home:
                homeView
            case .nearby:
                nearbyView
            case .projectCode:
                projectCodeView
            }
        }
    }

    private var homeView: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("蓝牙状态: \(stateText)")
                Spacer()
                scanButton
            }
            Text("点击按钮开始/停止扫描。切换到“附近蓝牙”查看设备列表并连接/读写。")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding()
    }

    private var projectCodeView: some View {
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

    private var nearbyView: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("蓝牙状态: \(stateText)")
                Spacer()
                scanButton
            }

            List(vm.devices) { device in
                Button {
                    vm.connect(device)
                } label: {
                    HStack {
                        VStack(alignment: .leading) {
                            Text(device.name).fontWeight(.semibold)
                            Text(device.peripheral.identifier.uuidString)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        HStack(spacing: 6) {
                            signalBars(rssi: device.rssi)
                            Text("RSSI: \(device.rssi)")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .frame(minHeight: 240)

            GroupBox("连接") {
                HStack {
                    Text("连接状态: \(vm.connectionState)")
                    Spacer()
                    if vm.connectedPeripheral != nil {
                        Button("断开") { vm.disconnect() }
                    }
                }
            }

            GroupBox("读写参数") {
                VStack(alignment: .leading, spacing: 8) {
                    TextField("服务 UUID", text: $serviceUUID)
                        .textFieldStyle(.roundedBorder)
                    TextField("特征 UUID", text: $characteristicUUID)
                        .textFieldStyle(.roundedBorder)
                    HStack {
                        TextField("写入十六进制，例如 01A0FF", text: $writeHex)
                            .textFieldStyle(.roundedBorder)
                        Button("读取") {
                            vm.read(service: serviceUUID, characteristic: characteristicUUID)
                        }
                        Button("写入") {
                            vm.write(service: serviceUUID, characteristic: characteristicUUID, hex: writeHex)
                        }
                    }
                }
            }

            GroupBox("日志") {
                ScrollView {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(Array(vm.logs.enumerated()), id: \.offset) { _, line in
                            Text(line).font(.footnote).monospaced()
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(minHeight: 160)
            }

            Spacer()
        }
        .padding()
    }

    private var scanButton: some View {
        HStack(spacing: 8) {
            if vm.isScanning {
                ProgressView().scaleEffect(0.9)
            }
            Button(vm.isScanning ? "停止扫描" : "开始扫描") {
                vm.isScanning ? vm.stopScan() : vm.startScan()
            }
            .disabled(vm.bluetoothState != .poweredOn)
        }
    }

    private var stateText: String {
        switch vm.bluetoothState {
        case .unknown: return "未知"
        case .resetting: return "重置中"
        case .unsupported: return "不支持"
        case .unauthorized: return "未授权"
        case .poweredOff: return "已关闭"
        case .poweredOn: return "已开启"
        @unknown default: return "未知"
        }
    }

    private func signalBars(rssi: Int) -> some View {
        let level = signalLevel(for: rssi)
        return HStack(spacing: 2) {
            ForEach(1...4, id: \.self) { idx in
                Capsule()
                    .fill(idx <= level ? Color.accentColor : Color.secondary.opacity(0.3))
                    .frame(width: 4, height: CGFloat(idx) * 6 + 4)
            }
        }
        .accessibilityLabel("信号强度 \(level) / 4")
    }

    private func signalLevel(for rssi: Int) -> Int {
        switch rssi {
        case let x where x > -50: return 4
        case let x where x > -65: return 3
        case let x where x > -80: return 2
        default: return 1
        }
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
        let xOffset = width * (1.0 - 1.0/4.8 - 1.0/7.0) // move left to drop the rightmost ~1/6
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

private enum SidebarSelection: Hashable {
    case home
    case nearby
    case projectCode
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
