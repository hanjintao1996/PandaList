// make_icon.swift —— 从一张方形图片生成 macOS 标准 .iconset
//
// 处理流程：
//   1. 扫描像素，找出纯白背景中的「圆角卡片」包围盒（阴影很淡，用阈值排除）
//   2. 裁掉白边与阴影
//   3. 按 Apple 图标网格重绘：1024 画布 / 卡片占 ~82.4%，四角透明留白
//   4. 以圆角路径遮罩，输出 16pt ~ 512pt@2x 全套尺寸
//
// 用法：make_icon <源图片> <输出 iconset 目录>

import AppKit
import Foundation

let args = CommandLine.arguments
guard args.count >= 3 else {
    FileHandle.standardError.write("用法：make_icon <源图片> <输出目录>\n".data(using: .utf8)!)
    exit(2)
}

let srcPath = args[1]
let outDir = args[2]

/// 卡片在画布中的占比（Apple Big Sur 图标模板：824 / 1024）
let tileRatio: CGFloat = 0.824
/// 圆角半径相对卡片边长的比例（185 / 824）
let cornerRatio: CGFloat = 0.2237
/// 判定「非背景」的阈值：255 - 最小通道值 超过该值即视为内容
let bgThreshold: CGFloat = 12
/// 裁切时向内收一点，去掉圆角处的抗锯齿白边
let cropInsetRatio: CGFloat = 0.004

// MARK: - 读取像素

guard let srcImage = NSImage(contentsOfFile: srcPath),
      let tiff = srcImage.tiffRepresentation,
      let rep = NSBitmapImageRep(data: tiff),
      let cgSource = rep.cgImage else {
    FileHandle.standardError.write("无法读取图片：\(srcPath)\n".data(using: .utf8)!)
    exit(1)
}

let width = cgSource.width
let height = cgSource.height

// 统一转成 RGBA8 便于逐像素扫描
let bytesPerRow = width * 4
var pixels = [UInt8](repeating: 0, count: bytesPerRow * height)
guard let probe = CGContext(data: &pixels,
                            width: width,
                            height: height,
                            bitsPerComponent: 8,
                            bytesPerRow: bytesPerRow,
                            space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
    FileHandle.standardError.write("无法创建位图上下文\n".data(using: .utf8)!)
    exit(1)
}
probe.draw(cgSource, in: CGRect(x: 0, y: 0, width: width, height: height))

// MARK: - 找出卡片包围盒

var minX = width, minY = height, maxX = -1, maxY = -1
for y in 0..<height {
    for x in 0..<width {
        let i = y * bytesPerRow + x * 4
        let r = CGFloat(pixels[i])
        let g = CGFloat(pixels[i + 1])
        let b = CGFloat(pixels[i + 2])
        if 255 - min(r, min(g, b)) > bgThreshold {
            if x < minX { minX = x }
            if x > maxX { maxX = x }
            if y < minY { minY = y }
            if y > maxY { maxY = y }
        }
    }
}

guard maxX > minX, maxY > minY else {
    FileHandle.standardError.write("未能在图片中找到主体内容\n".data(using: .utf8)!)
    exit(1)
}

// 取正方形，居中裁切
var side = CGFloat(max(maxX - minX + 1, maxY - minY + 1))
var originX = CGFloat(minX) + (CGFloat(maxX - minX + 1) - side) / 2
var originY = CGFloat(minY) + (CGFloat(maxY - minY + 1) - side) / 2

// 向内收一点，去掉抗锯齿白边
let inset = side * cropInsetRatio
side -= inset * 2
originX += inset
originY += inset

let cropRect = CGRect(x: originX, y: originY, width: side, height: side).integral
guard let cropped = cgSource.cropping(to: cropRect) else {
    FileHandle.standardError.write("裁切失败\n".data(using: .utf8)!)
    exit(1)
}

print("源尺寸 \(width)x\(height) · 主体包围盒 (\(minX),\(minY))-(\(maxX),\(maxY)) · 裁切边长 \(Int(side))")

// MARK: - 生成各尺寸

let fm = FileManager.default
try? fm.createDirectory(atPath: outDir, withIntermediateDirectories: true)

/// (文件名, 像素尺寸)
let variants: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

for (name, px) in variants {
    let size = CGFloat(px)
    guard let ctx = CGContext(data: nil,
                              width: px,
                              height: px,
                              bitsPerComponent: 8,
                              bytesPerRow: 0,
                              space: CGColorSpaceCreateDeviceRGB(),
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
        exit(1)
    }
    ctx.clear(CGRect(x: 0, y: 0, width: size, height: size))
    ctx.interpolationQuality = .high

    let tileSide = size * tileRatio
    let tileRect = CGRect(x: (size - tileSide) / 2,
                          y: (size - tileSide) / 2,
                          width: tileSide,
                          height: tileSide)
    let radius = tileSide * cornerRatio
    let path = CGPath(roundedRect: tileRect,
                      cornerWidth: radius,
                      cornerHeight: radius,
                      transform: nil)

    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()
    ctx.draw(cropped, in: tileRect)
    ctx.restoreGState()

    guard let out = ctx.makeImage() else { exit(1) }
    let outURL = URL(fileURLWithPath: outDir).appendingPathComponent(name)
    let bmp = NSBitmapImageRep(cgImage: out)
    guard let data = bmp.representation(using: .png, properties: [:]) else { exit(1) }
    try data.write(to: outURL)
}

print("已生成 \(variants.count) 个尺寸 → \(outDir)")
