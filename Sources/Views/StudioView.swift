import SwiftUI
import PhotosUI
import AVFoundation
import UniformTypeIdentifiers

struct StudioView: View {
    @EnvironmentObject private var libraryStore: LibraryStore
    @StateObject private var recorder = AudioRecorderService()

    @Binding var importedLibraryAsset: LibraryItem?

    // Fuente visual
    @State private var visualKind: VisualSourceKind = .image
    @State private var previewImage: UIImage?
    @State private var videoURL: URL?
    @State private var photoPickerItem: PhotosPickerItem?

    // Encuadre 1:1 interactivo
    @State private var zoom: CGFloat = 1.0
    @State private var offset: CGSize = .zero
    @State private var dragStartOffset: CGSize = .zero
    @State private var matte: MattePreset = .transparent

    // Audio & Recorte
    @State private var audioMode: AudioMode = .replace
    @State private var externalAudioURL: URL?
    @State private var audioDisplayName: String = "Sin audio cargado"
    @State private var durationCap: DurationCap = .five
    @State private var totalDuration: Double = 5.0
    @State private var trimStart: Double = 0.0
    @State private var trimEnd: Double = 5.0
    @State private var audioOffset: Double = 0.0

    // Reproducción de vista previa
    @State private var audioPlayer: AVAudioPlayer?
    @State private var isPlayingPreview = false

    // Hojas y alertas
    @State private var showAudioImporter = false
    @State private var showShareSheet = false
    @State private var shareItems: [Any] = []
    @State private var isExporting = false
    @State private var statusBanner: String?
    @State private var showInfoSheet = false

    private let previewSide: CGFloat = 290

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    // 1. Visor 1:1 interactivo estilo StikSound
                    canvasSection

                    // 2. Controles rápidos de imagen/video y fondo
                    framingControlsCard

                    // 3. Sección de Audio (Original / Reemplazar / Sin audio + Mic + 5s/10s)
                    audioControlsCard

                    // 4. Botones de exportación claros para pulgar
                    exportButtonsCard

                    if let statusBanner {
                        Text(statusBanner)
                            .font(.footnote)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("StikSound")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        showInfoSheet = true
                    } label: {
                        Image(systemName: "info.circle")
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        resetWorkspace()
                    } label: {
                        Image(systemName: "xmark.circle")
                    }
                    .disabled(previewImage == nil && externalAudioURL == nil)
                }
            }
            .onChange(of: photoPickerItem) { item in
                Task { await handlePickedMedia(item) }
            }
            .onChange(of: importedLibraryAsset) { item in
                guard let item else { return }
                loadFromLibrary(item)
                importedLibraryAsset = nil
            }
            .fileImporter(
                isPresented: $showAudioImporter,
                allowedContentTypes: [.audio, .mpeg4Audio, .mp3, .wav]
            ) { result in
                if case .success(let url) = result {
                    copyAudioToTemp(url)
                }
            }
            .sheet(isPresented: $showShareSheet) {
                ActivityShareSheet(items: shareItems)
            }
            .sheet(isPresented: $showInfoSheet) {
                AboutSheetView()
            }
        }
    }

    // MARK: - 1. Visor 1:1
    private var canvasSection: some View {
        VStack(spacing: 10) {
            ZStack {
                if matte == .transparent {
                    CheckerboardView()
                } else {
                    matte.swiftUIColor
                }

                if let image = previewImage {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: previewSide, height: previewSide)
                        .scaleEffect(zoom)
                        .offset(offset)
                        .clipped()
                        .gesture(
                            DragGesture()
                                .onChanged { val in
                                    offset = CGSize(
                                        width: dragStartOffset.width + val.translation.width,
                                        height: dragStartOffset.height + val.translation.height
                                    )
                                }
                                .onEnded { _ in
                                    dragStartOffset = offset
                                }
                        )
                } else {
                    VStack(spacing: 10) {
                        Image(systemName: "photo.badge.plus")
                            .font(.system(size: 42))
                            .foregroundColor(.purple)
                        Text("Toca abajo para elegir\nfoto, GIF o video")
                            .font(.subheadline)
                            .multilineTextAlignment(.center)
                            .foregroundColor(.secondary)
                    }
                    .padding()
                }

                // Etiqueta flotante de formato y duración
                VStack {
                    HStack {
                        Text(visualKind == .video ? "VIDEO 1:1" : "STICKER 1:1")
                            .font(.caption2.bold())
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(.ultraThinMaterial, in: Capsule())
                        Spacer()
                        Text("512×512 · \(String(format: "%.1fs", max(0, trimEnd - trimStart)))")
                            .font(.caption2.bold())
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(.ultraThinMaterial, in: Capsule())
                    }
                    Spacer()
                }
                .padding(10)
            }
            .frame(width: previewSide, height: previewSide)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(Color.purple.opacity(0.45), lineWidth: 1.5)
            )
            .shadow(color: .black.opacity(0.35), radius: 10, y: 4)

            HStack(spacing: 12) {
                PhotosPicker(selection: $photoPickerItem, matching: .any(of: [.images, .videos])) {
                    Label("Foto o Video", systemImage: "photo.on.rectangle")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Color.purple.opacity(0.2), in: RoundedRectangle(cornerRadius: 12))
                }

                Button {
                    toggleAudioPreview()
                } label: {
                    Label(isPlayingPreview ? "Detener" : "Probar", systemImage: isPlayingPreview ? "stop.fill" : "play.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Color.secondary.opacity(0.18), in: RoundedRectangle(cornerRadius: 12))
                }
                .disabled(externalAudioURL == nil && videoURL == nil)
            }
        }
    }

    // MARK: - 2. Encuadre y fondo
    private var framingControlsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Encuadre 1:1", systemImage: "crop")
                    .font(.headline)
                Spacer()
                Button("Centrar") {
                    zoom = 1.0
                    offset = .zero
                    dragStartOffset = .zero
                }
                .font(.caption.weight(.semibold))
            }

            HStack {
                Text("Zoom \(String(format: "%.1f×", zoom))")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .frame(width: 72, alignment: .leading)
                Slider(value: $zoom, in: 1.0...4.0, step: 0.05)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(MattePreset.allCases) { preset in
                        Button {
                            matte = preset
                        } label: {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(preset == .transparent ? Color.gray.opacity(0.4) : preset.swiftUIColor)
                                    .frame(width: 14, height: 14)
                                    .overlay(Circle().stroke(Color.white.opacity(0.6), lineWidth: 1))
                                Text(preset.rawValue)
                                    .font(.caption.weight(.medium))
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(
                                matte == preset ? Color.purple.opacity(0.35) : Color.secondary.opacity(0.14),
                                in: Capsule()
                            )
                        }
                        .foregroundColor(.primary)
                    }
                }
            }
        }
        .padding(14)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    // MARK: - 3. Audio y recorte
    private var audioControlsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Sonido", systemImage: "waveform")
                    .font(.headline)
                Spacer()
                Picker("Tope", selection: $durationCap) {
                    ForEach(DurationCap.allCases) { cap in
                        Text(cap.label).tag(cap)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 110)
                .onChange(of: durationCap) { cap in
                    if trimEnd - trimStart > cap.rawValue {
                        trimEnd = min(totalDuration, trimStart + cap.rawValue)
                    }
                }
            }

            Picker("Modo de audio", selection: $audioMode) {
                ForEach(AudioMode.allCases) { m in
                    Text(m.rawValue).tag(m)
                }
            }
            .pickerStyle(.segmented)

            if audioMode == .replace {
                HStack(spacing: 10) {
                    Button {
                        showAudioImporter = true
                    } label: {
                        Label("Subir audio", systemImage: "music.note.list")
                            .font(.subheadline.weight(.medium))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(Color.secondary.opacity(0.18), in: RoundedRectangle(cornerRadius: 10))
                    }

                    Button {
                        recorder.toggleRecording { recordedURL in
                            Task { await setExternalAudio(url: recordedURL, name: "Grabación de voz.m4a") }
                        }
                    } label: {
                        Label(
                            recorder.isRecording
                                ? "Parar (\(String(format: "%.1fs", recorder.elapsedSeconds)))"
                                : "Grabar voz",
                            systemImage: recorder.isRecording ? "stop.circle.fill" : "mic.fill"
                        )
                        .font(.subheadline.weight(.medium))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(
                            recorder.isRecording ? Color.red.opacity(0.35) : Color.purple.opacity(0.22),
                            in: RoundedRectangle(cornerRadius: 10)
                        )
                    }
                }

                Text(audioDisplayName)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }

            // Recorte de tramo con tope 5s / 10s
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Inicio: \(String(format: "%.1fs", trimStart))")
                    Spacer()
                    Text("Fin: \(String(format: "%.1fs", trimEnd))")
                    Spacer()
                    Text("Tramo: \(String(format: "%.1fs", max(0, trimEnd - trimStart)))")
                        .fontWeight(.semibold)
                        .foregroundColor(.purple)
                }
                .font(.caption)

                Slider(value: $trimStart, in: 0...max(0.5, totalDuration - 0.3), step: 0.1)
                    .onChange(of: trimStart) { newStart in
                        if trimEnd < newStart + 0.3 {
                            trimEnd = min(totalDuration, newStart + 0.5)
                        }
                        if trimEnd - newStart > durationCap.rawValue {
                            trimEnd = min(totalDuration, newStart + durationCap.rawValue)
                        }
                    }

                Slider(value: $trimEnd, in: min(totalDuration, trimStart + 0.3)...max(0.6, totalDuration), step: 0.1)
                    .onChange(of: trimEnd) { newEnd in
                        if newEnd - trimStart > durationCap.rawValue {
                            trimStart = max(0, newEnd - durationCap.rawValue)
                        }
                    }

                if audioMode == .replace && visualKind == .video {
                    HStack {
                        Text("Desfase audio: \(String(format: "%.1fs", audioOffset))")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        Spacer()
                        Stepper("", value: $audioOffset, in: 0...10, step: 0.2)
                            .labelsHidden()
                    }
                }
            }
        }
        .padding(14)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    // MARK: - 4. Exportación
    private var exportButtonsCard: some View {
        VStack(spacing: 10) {
            Button {
                Task { await runMP4Export() }
            } label: {
                HStack {
                    Spacer()
                    if isExporting {
                        ProgressView().tint(.white)
                    } else {
                        Label("Crear y compartir MP4 con sonido", systemImage: "paperplane.fill")
                            .font(.headline)
                    }
                    Spacer()
                }
                .padding(.vertical, 14)
                .background(previewImage == nil ? Color.gray.opacity(0.4) : Color.purple, in: RoundedRectangle(cornerRadius: 14))
                .foregroundColor(.white)
            }
            .disabled(previewImage == nil || isExporting)

            Button {
                exportStaticPNG()
            } label: {
                HStack {
                    Spacer()
                    Label("Exportar solo sticker PNG 512×512", systemImage: "square.and.arrow.up")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                }
                .padding(.vertical, 12)
                .background(Color.secondary.opacity(0.18), in: RoundedRectangle(cornerRadius: 14))
            }
            .disabled(previewImage == nil || isExporting)
        }
    }

    // MARK: - Helpers
    private func handlePickedMedia(_ item: PhotosPickerItem?) async {
        guard let item else { return }
        if let data = try? await item.loadTransferable(type: Data.self) {
            if let img = UIImage(data: data) {
                let url = FileManager.default.temporaryDirectory
                    .appendingPathComponent("img_\(UUID().uuidString).png")
                try? data.write(to: url)
                await MainActor.run {
                    self.visualKind = .image
                    self.previewImage = img
                    self.videoURL = nil
                    self.audioMode = .replace
                    self.zoom = 1.0
                    self.offset = .zero
                    self.dragStartOffset = .zero
                    self.statusBanner = "Imagen cargada. Ahora agrega un audio o graba con el micrófono."
                    if libraryStore.hasConsent && libraryStore.autoSaveOnImport {
                        libraryStore.saveAsset(from: url, name: "Sticker imagen", type: .sticker)
                    }
                }
            } else {
                let url = FileManager.default.temporaryDirectory
                    .appendingPathComponent("vid_\(UUID().uuidString).mp4")
                try? data.write(to: url)
                let dur = await StickerExportEngine.loadDuration(url: url)
                let thumb = await StickerExportEngine.generateThumbnail(videoURL: url)
                await MainActor.run {
                    self.visualKind = .video
                    self.videoURL = url
                    self.previewImage = thumb
                    self.audioMode = .original
                    self.totalDuration = max(0.5, dur)
                    self.trimStart = 0
                    self.trimEnd = min(self.totalDuration, durationCap.rawValue)
                    self.zoom = 1.0
                    self.offset = .zero
                    self.dragStartOffset = .zero
                    self.statusBanner = "Video cargado (\(String(format: "%.1fs", dur))). Ajusta el encuadre y el tramo."
                    if libraryStore.hasConsent && libraryStore.autoSaveOnImport {
                        libraryStore.saveAsset(from: url, name: "Clip de video", type: .sticker)
                    }
                }
            }
        }
    }

    private func copyAudioToTemp(_ url: URL) {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        let dst = FileManager.default.temporaryDirectory
            .appendingPathComponent("aud_\(UUID().uuidString)_\(url.lastPathComponent)")
        do {
            try FileManager.default.copyItem(at: url, to: dst)
            Task { await setExternalAudio(url: dst, name: url.lastPathComponent) }
        } catch {
            statusBanner = "No se pudo leer el audio seleccionado."
        }
    }

    private func setExternalAudio(url: URL, name: String) async {
        let dur = await StickerExportEngine.loadDuration(url: url)
        await MainActor.run {
            self.externalAudioURL = url
            self.audioDisplayName = "\(name) (\(String(format: "%.1fs", dur)))"
            self.audioMode = .replace
            if visualKind == .image {
                self.totalDuration = max(0.5, dur)
                self.trimStart = 0
                self.trimEnd = min(self.totalDuration, durationCap.rawValue)
            }
            self.statusBanner = "Audio listo."
            if libraryStore.hasConsent && libraryStore.autoSaveOnImport {
                libraryStore.saveAsset(from: url, name: name, type: .audio)
            }
        }
    }

    private func loadFromLibrary(_ item: LibraryItem) {
        let url = libraryStore.fileURL(for: item)
        if item.type == .audio {
            Task { await setExternalAudio(url: url, name: item.name) }
        } else if let data = try? Data(contentsOf: url), let img = UIImage(data: data) {
            visualKind = .image
            previewImage = img
            videoURL = nil
            statusBanner = "Cargado desde tu Biblioteca: \(item.name)"
        } else {
            Task {
                let dur = await StickerExportEngine.loadDuration(url: url)
                let thumb = await StickerExportEngine.generateThumbnail(videoURL: url)
                await MainActor.run {
                    visualKind = .video
                    videoURL = url
                    previewImage = thumb
                    totalDuration = max(0.5, dur)
                    trimStart = 0
                    trimEnd = min(totalDuration, durationCap.rawValue)
                    statusBanner = "Cargado desde tu Biblioteca: \(item.name)"
                }
            }
        }
    }

    private func toggleAudioPreview() {
        if isPlayingPreview {
            audioPlayer?.stop()
            isPlayingPreview = false
            return
        }
        guard let url = (audioMode == .replace ? externalAudioURL : videoURL) else { return }
        do {
            let player = try AVAudioPlayer(contentsOf: url)
            player.currentTime = trimStart
            player.play()
            audioPlayer = player
            isPlayingPreview = true
            let playLen = max(0.3, trimEnd - trimStart)
            DispatchQueue.main.asyncAfter(deadline: .now() + playLen) {
                if self.audioPlayer === player {
                    player.stop()
                    self.isPlayingPreview = false
                }
            }
        } catch {
            statusBanner = "No se pudo reproducir la vista previa de audio."
        }
    }

    private func runMP4Export() async {
        isExporting = true
        statusBanner = "Generando MP4 512×512…"
        defer { isExporting = false }

        do {
            let url = try await StickerExportEngine.exportMP4(
                kind: visualKind,
                image: previewImage,
                videoURL: videoURL,
                audioMode: audioMode,
                externalAudioURL: externalAudioURL,
                trimStart: trimStart,
                trimEnd: trimEnd,
                audioOffset: audioOffset,
                zoom: zoom,
                offset: offset,
                previewSide: previewSide,
                matte: matte
            )
            shareItems = [url]
            statusBanner = "MP4 listo (512×512). Guárdalo o compártelo."
            showShareSheet = true
        } catch {
            statusBanner = error.localizedDescription
        }
    }

    private func exportStaticPNG() {
        guard let previewImage else { return }
        do {
            let url = try StickerExportEngine.exportStaticStickerPNG(
                image: previewImage,
                zoom: zoom,
                offset: offset,
                previewSide: previewSide,
                matte: matte
            )
            shareItems = [url]
            statusBanner = "Sticker PNG 512×512 listo."
            showShareSheet = true
        } catch {
            statusBanner = error.localizedDescription
        }
    }

    private func resetWorkspace() {
        audioPlayer?.stop()
        isPlayingPreview = false
        previewImage = nil
        videoURL = nil
        externalAudioURL = nil
        audioDisplayName = "Sin audio cargado"
        zoom = 1.0
        offset = .zero
        dragStartOffset = .zero
        trimStart = 0
        trimEnd = 5.0
        totalDuration = 5.0
        statusBanner = nil
    }
}

struct CheckerboardView: View {
    var body: some View {
        Canvas { ctx, size in
            let tile: CGFloat = 16
            for row in 0..<Int(ceil(size.height / tile)) {
                for col in 0..<Int(ceil(size.width / tile)) {
                    let isLight = (row + col) % 2 == 0
                    let rect = CGRect(x: CGFloat(col) * tile, y: CGFloat(row) * tile, width: tile, height: tile)
                    ctx.fill(Path(rect), with: .color(isLight ? Color.white.opacity(0.14) : Color.white.opacity(0.05)))
                }
            }
        }
    }
}

struct ActivityShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

struct AboutSheetView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Acerca de StikSound iOS") {
                    Text("Estudio local 100% en tu dispositivo inspirado en SilverFeit/StikSound. Ningún archivo se sube a servidores externos.")
                }
                Section("Compatibilidad con WhatsApp") {
                    Text("• El MP4 512×512 incluye tu encuadre 1:1 y audio recortado (hasta 10 s), listo para guardarse en Fotos o compartirse.\n• El sticker PNG 512×512 conserva transparencia para apps de stickers de WhatsApp.\n• Cuando WhatsApp habilite stickers con sonido nativos en iOS, podrás usar directamente tus clips exportados.")
                }
            }
            .navigationTitle("Información")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Listo") { dismiss() }
                }
            }
        }
    }
}
