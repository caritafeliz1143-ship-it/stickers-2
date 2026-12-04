import Foundation
import AVFoundation
import UIKit

enum ExportError: LocalizedError {
    case missingVisual
    case missingAudio
    case invalidDuration
    case writerFailed(String)

    var errorDescription: String? {
        switch self {
        case .missingVisual: return "Primero elige una imagen o video."
        case .missingAudio: return "Agrega un archivo de audio o graba con el micrófono."
        case .invalidDuration: return "El tramo seleccionado debe durar al menos 0.3 segundos."
        case .writerFailed(let msg): return "No se pudo exportar: \(msg)"
        }
    }
}

final class StickerExportEngine {
    static let outputSize: CGFloat = 512

    static func loadDuration(url: URL) async -> Double {
        let asset = AVURLAsset(url: url)
        do {
            let duration = try await asset.load(.duration)
            let secs = CMTimeGetSeconds(duration)
            return (secs.isFinite && secs > 0) ? secs : 5.0
        } catch {
            return 5.0
        }
    }

    static func generateThumbnail(videoURL: URL) async -> UIImage? {
        let asset = AVURLAsset(url: videoURL)
        let gen = AVAssetImageGenerator(asset: asset)
        gen.appliesPreferredTrackTransform = true
        gen.maximumSize = CGSize(width: 512, height: 512)
        return await withCheckedContinuation { cont in
            gen.generateCGImagesAsynchronously(forTimes: [NSValue(time: .zero)]) { _, cgImage, _, _, _ in
                if let cgImage {
                    cont.resume(returning: UIImage(cgImage: cgImage))
                } else {
                    cont.resume(returning: nil)
                }
            }
        }
    }

    /// Renderiza una imagen 512x512 respetando el zoom (1x-4x), desplazamiento y fondo matte.
    static func renderSquareSticker(
        image: UIImage,
        zoom: CGFloat,
        offset: CGSize,
        previewSide: CGFloat,
        matte: MattePreset
    ) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = (matte != .transparent)
        let size = CGSize(width: outputSize, height: outputSize)
        let renderer = UIGraphicsImageRenderer(size: size, format: format)

        return renderer.image { ctx in
            if matte != .transparent {
                matte.uiColor.setFill()
                ctx.fill(CGRect(origin: .zero, size: size))
            }

            let baseScale = max(outputSize / image.size.width, outputSize / image.size.height)
            let finalScale = baseScale * max(1.0, min(zoom, 4.0))
            let drawW = image.size.width * finalScale
            let drawH = image.size.height * finalScale
            let ratio = previewSide > 0 ? (outputSize / previewSide) : 1.0
            let dx = offset.width * ratio
            let dy = offset.height * ratio
            let origin = CGPoint(
                x: (outputSize - drawW) / 2.0 + dx,
                y: (outputSize - drawH) / 2.0 + dy
            )
            image.draw(in: CGRect(origin: origin, size: CGSize(width: drawW, height: drawH)))
        }
    }

    static func exportStaticStickerPNG(
        image: UIImage,
        zoom: CGFloat,
        offset: CGSize,
        previewSide: CGFloat,
        matte: MattePreset
    ) throws -> URL {
        let rendered = renderSquareSticker(
            image: image,
            zoom: zoom,
            offset: offset,
            previewSide: previewSide,
            matte: matte
        )
        guard let data = rendered.pngData() else {
            throw ExportError.writerFailed("No se pudo generar el PNG.")
        }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("StikSound_sticker_\(Int(Date().timeIntervalSince1970)).png")
        try data.write(to: url)
        return url
    }

    /// Exporta un MP4 cuadrado 512x512 real (H.264 + AAC) desde Imagen o Video + Audio recortado.
    static func exportMP4(
        kind: VisualSourceKind,
        image: UIImage?,
        videoURL: URL?,
        audioMode: AudioMode,
        externalAudioURL: URL?,
        trimStart: Double,
        trimEnd: Double,
        audioOffset: Double,
        zoom: CGFloat,
        offset: CGSize,
        previewSide: CGFloat,
        matte: MattePreset
    ) async throws -> URL {
        let duration = trimEnd - trimStart
        guard duration >= 0.3 else { throw ExportError.invalidDuration }

        let tempDir = FileManager.default.temporaryDirectory
        let finalURL = tempDir.appendingPathComponent("StikSound_\(Int(Date().timeIntervalSince1970)).mp4")
        if FileManager.default.fileExists(atPath: finalURL.path) {
            try? FileManager.default.removeItem(at: finalURL)
        }

        let baseVideoURL: URL
        if kind == .image {
            guard let image else { throw ExportError.missingVisual }
            let solidMatte: MattePreset = (matte == .transparent) ? .black : matte
            let square = renderSquareSticker(
                image: image,
                zoom: zoom,
                offset: offset,
                previewSide: previewSide,
                matte: solidMatte
            )
            baseVideoURL = try await writeStaticImageVideo(image: square, duration: duration)
        } else {
            guard let videoURL else { throw ExportError.missingVisual }
            baseVideoURL = videoURL
        }

        let composition = AVMutableComposition()
        let videoAsset = AVURLAsset(url: baseVideoURL)
        let videoTracks = try await videoAsset.loadTracks(withMediaType: .video)
        guard let srcVideoTrack = videoTracks.first,
              let compVideoTrack = composition.addMutableTrack(
                withMediaType: .video,
                preferredTrackID: kCMPersistentTrackID_Invalid
              ) else {
            throw ExportError.writerFailed("No se encontró pista de video.")
        }

        let videoRangeStart = (kind == .image) ? 0.0 : trimStart
        let videoRange = CMTimeRange(
            start: CMTime(seconds: videoRangeStart, preferredTimescale: 600),
            duration: CMTime(seconds: duration, preferredTimescale: 600)
        )
        try compVideoTrack.insertTimeRange(videoRange, of: srcVideoTrack, at: .zero)

        // VideoComposition 512x512 para recortar video real en 1:1 con zoom
        var videoComposition: AVMutableVideoComposition? = nil
        if kind == .video {
            let naturalSize = try await srcVideoTrack.load(.naturalSize)
            let preferredTransform = try await srcVideoTrack.load(.preferredTransform)
            let transformedRect = CGRect(origin: .zero, size: naturalSize).applying(preferredTransform)
            let renderW = abs(transformedRect.width)
            let renderH = abs(transformedRect.height)

            let baseScale = max(outputSize / max(1, renderW), outputSize / max(1, renderH))
            let finalScale = baseScale * max(1.0, min(zoom, 4.0))
            let scaledW = renderW * finalScale
            let scaledH = renderH * finalScale
            let ratio = previewSide > 0 ? (outputSize / previewSide) : 1.0

            let tx = (outputSize - scaledW) / 2.0 + offset.width * ratio
            let ty = (outputSize - scaledH) / 2.0 + offset.height * ratio

            var finalTransform = preferredTransform
            finalTransform = finalTransform.concatenating(CGAffineTransform(translationX: -transformedRect.minX, y: -transformedRect.minY))
            finalTransform = finalTransform.concatenating(CGAffineTransform(scaleX: finalScale, y: finalScale))
            finalTransform = finalTransform.concatenating(CGAffineTransform(translationX: tx, y: ty))

            let layerInstruction = AVMutableVideoCompositionLayerInstruction(assetTrack: compVideoTrack)
            layerInstruction.setTransform(finalTransform, at: .zero)

            let instruction = AVMutableVideoCompositionInstruction()
            instruction.timeRange = CMTimeRange(start: .zero, duration: CMTime(seconds: duration, preferredTimescale: 600))
            instruction.layerInstructions = [layerInstruction]

            let vc = AVMutableVideoComposition()
            vc.renderSize = CGSize(width: outputSize, height: outputSize)
            vc.frameDuration = CMTime(value: 1, timescale: 24)
            vc.instructions = [instruction]
            videoComposition = vc
        }

        // Gestión de los 3 modos de audio (Original, Reemplazar, Sin audio)
        if audioMode != .mute {
            let audioSourceURL: URL? = (audioMode == .original && kind == .video) ? videoURL : externalAudioURL
            if let audioSourceURL {
                let audioAsset = AVURLAsset(url: audioSourceURL)
                let audioTracks = try await audioAsset.loadTracks(withMediaType: .audio)
                if let srcAudio = audioTracks.first,
                   let compAudio = composition.addMutableTrack(
                    withMediaType: .audio,
                    preferredTrackID: kCMPersistentTrackID_Invalid
                   ) {
                    let audioAssetDuration = await loadDuration(url: audioSourceURL)
                    let audioStart = (audioMode == .original && kind == .video)
                        ? trimStart
                        : max(0, trimStart + audioOffset)
                    let available = max(0.2, audioAssetDuration - audioStart)
                    let clippedDur = min(duration, available)
                    let audioRange = CMTimeRange(
                        start: CMTime(seconds: audioStart, preferredTimescale: 600),
                        duration: CMTime(seconds: clippedDur, preferredTimescale: 600)
                    )
                    try compAudio.insertTimeRange(audioRange, of: srcAudio, at: .zero)
                }
            } else if kind == .image && audioMode == .replace {
                throw ExportError.missingAudio
            }
        }

        guard let exportSession = AVAssetExportSession(
            asset: composition,
            presetName: AVAssetExportPresetHighestQuality
        ) else {
            throw ExportError.writerFailed("No se pudo crear la sesión de exportación.")
        }
        exportSession.outputURL = finalURL
        exportSession.outputFileType = .mp4
        exportSession.shouldOptimizeForNetworkUse = true
        exportSession.videoComposition = videoComposition

        await exportSession.export()

        if exportSession.status != .completed {
            throw ExportError.writerFailed(exportSession.error?.localizedDescription ?? "Error al exportar MP4")
        }
        return finalURL
    }

    private static func writeStaticImageVideo(image: UIImage, duration: Double) async throws -> URL {
        let outURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("stiksound_static_\(UUID().uuidString).mp4")
        if FileManager.default.fileExists(atPath: outURL.path) {
            try? FileManager.default.removeItem(at: outURL)
        }

        let writer = try AVAssetWriter(outputURL: outURL, fileType: .mp4)
        let settings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: Int(outputSize),
            AVVideoHeightKey: Int(outputSize)
        ]
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        input.expectsMediaDataInRealTime = false

        let attrs: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32ARGB),
            kCVPixelBufferWidthKey as String: Int(outputSize),
            kCVPixelBufferHeightKey as String: Int(outputSize)
        ]
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: attrs
        )

        guard writer.canAdd(input) else {
            throw ExportError.writerFailed("No se pudo configurar el codificador H.264.")
        }
        writer.add(input)
        writer.startWriting()
        writer.startSession(atSourceTime: .zero)

        guard let buffer = pixelBuffer(from: image) else {
            throw ExportError.writerFailed("No se pudo crear el cuadro de imagen.")
        }

        let fps: Int32 = 15
        let totalFrames = max(2, Int(ceil(duration * Double(fps))))
        for frame in 0..<totalFrames {
            while !input.isReadyForMoreMediaData {
                try await Task.sleep(nanoseconds: 10_000_000)
            }
            let time = CMTime(value: CMTimeValue(frame), timescale: fps)
            adaptor.append(buffer, withPresentationTime: time)
        }

        input.markAsFinished()
        await writer.finishWriting()
        if writer.status != .completed {
            throw ExportError.writerFailed(writer.error?.localizedDescription ?? "Fallo al escribir video.")
        }
        return outURL
    }

    private static func pixelBuffer(from image: UIImage) -> CVPixelBuffer? {
        let width = Int(outputSize)
        let height = Int(outputSize)
        var pb: CVPixelBuffer?
        let status = CVPixelBufferCreate(
            kCFAllocatorDefault,
            width,
            height,
            kCVPixelFormatType_32ARGB,
            [kCVPixelBufferCGImageCompatibilityKey: true, kCVPixelBufferCGBitmapContextCompatibilityKey: true] as CFDictionary,
            &pb
        )
        guard status == kCVReturnSuccess, let pixelBuffer = pb else { return nil }

        CVPixelBufferLockBaseAddress(pixelBuffer, [])
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, []) }

        guard let context = CGContext(
            data: CVPixelBufferGetBaseAddress(pixelBuffer),
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(pixelBuffer),
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue
        ), let cgImage = image.cgImage else {
            return nil
        }

        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        return pixelBuffer
    }
}
