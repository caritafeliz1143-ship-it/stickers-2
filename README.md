# StikSound iOS (LiveContainer)

Estudio local de stickers con sonido para iPhone inspirado en [SilverFeit/StikSound](https://github.com/SilverFeit/StikSound), diseñado con interfaz nativa móvil en SwiftUI y listo para compilarse automáticamente como `.ipa` sin firmar para [LiveContainer](https://github.com/LiveContainer/LiveContainer).

## Qué incluye

* **Interfaz móvil limpia en 2 pestañas (`Crear` y `Biblioteca`):** Pensada para pantalla táctil y uso con una mano.
* **Visor cuadrado 1:1 interactivo (512×512):** Arrastra para mover el encuadre, haz zoom de `1.0×` a `4.0×` y elige fondo transparente o color sólido (matte).
* **3 modos de audio:** `Original` (del video), `Reemplazar` (subir MP3/M4A/WAV/OGG o grabar voz hasta 30 s con el micrófono) y `Sin audio`, con tope rápido `5s | 10s` y ajuste de desfase.
* **Exportación real en el dispositivo:** Genera archivos `.mp4` 512×512 con sonido (H.264 + AAC) o stickers `.png` 512×512 con transparencia listos para compartir o guardar en Fotos.
* **Biblioteca 100% local con consentimiento previo:** Guarda y marca como favoritos (★) tus stickers y audios sin subir nada a servidores externos.

## Cómo compilar el `.ipa` en GitHub Actions

1. Sube todo el contenido de este ZIP a la raíz de un repositorio de GitHub (asegúrate de que queden `.github/workflows/build-ipa.yml`, `project.yml`, `README.md` y la carpeta `Sources`).
2. Entra a **Actions → Build StikSound LiveContainer IPA → Run workflow**.
3. Al terminar en verde, descarga el artifact **`StikSound-iOS-LiveContainer-IPA`**, descomprímelo e importa **`StikSound-iOS-LiveContainer.ipa`** en [LiveContainer](https://github.com/LiveContainer/LiveContainer).
