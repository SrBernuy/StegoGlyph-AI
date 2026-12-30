<p align="center"><img src="docs/media/cover-es.png" width="100%" alt="StegoGlyph · Windows / Android / iOS"></p>

<p align="center"><a href="README.md">English</a> · <a href="README.es.md">Español</a> &nbsp; | &nbsp; <a href="docs/guide.es.md">Guía de uso</a> · <a href="https://github.com/SrBernuy/StegoGlyph-AI/releases/download/v1.0.0/StegoGlyph-1.0.0-Demo.mp4">Ver demostración</a> · <a href="https://github.com/SrBernuy/StegoGlyph-AI/releases/tag/v1.0.0">v1.0.0</a></p>

# StegoGlyph AI

StegoGlyph guarda un mensaje corto dentro de una fotografía y permite leerlo desde otro dispositivo. La aplicación trabaja en local y usa dos redes neuronales pequeñas para decidir dónde escribir y cómo recuperar el mensaje. La contraseña es opcional.

## Descargar

| Plataforma | Descarga | Instalación |
| --- | --- | --- |
| Windows x64 | [ZIP](https://github.com/SrBernuy/StegoGlyph-AI/releases/download/v1.0.0/StegoGlyph-1.0.0-Windows-x64.zip) | Extrae la carpeta completa y abre `stegoglyph.exe`. |
| Android ARM64 | [APK](https://github.com/SrBernuy/StegoGlyph-AI/releases/download/v1.0.0/StegoGlyph-1.0.0-Android-arm64.apk) | APK firmado para instalación manual. |
| iOS 15+ | [IPA](https://github.com/SrBernuy/StegoGlyph-AI/releases/download/v1.0.0/StegoGlyph-1.0.0-iOS-unsigned.ipa) | Firma el paquete antes de instalarlo. |

[Sumas SHA-256](https://github.com/SrBernuy/StegoGlyph-AI/releases/download/v1.0.0/SHA256SUMS.txt) · [Compilar desde el código](app/README.md)

## Prueba de un minuto

1. Descarga uno de los dos ejemplos. [PNG sin contraseña](https://github.com/SrBernuy/StegoGlyph-AI/releases/download/v1.0.0/StegoGlyph-1.0.0-Open.png) · [PNG protegido](https://github.com/SrBernuy/StegoGlyph-AI/releases/download/v1.0.0/StegoGlyph-1.0.0-Protected.png)
2. En **Decode**, pulsa **Choose image** y elige el PNG. Solo el segundo ejemplo pide la contraseña de demostración `demo`.
3. Pulsa **Decode image**. Ambos deben mostrar **Meet me by the lake at sunset.**

<p align="center"><img src="docs/media/demo.gif" width="266" alt="Codificación y lectura con contraseña en StegoGlyph"></p>

Para crear una imagen, abre **Encode**, elige una fotografía y escribe tu mensaje. Pulsa **Encode image** y luego **Save PNG**. La aplicación comprueba la lectura antes de ofrecerte guardar la copia.

## Qué conserva

El formato V14 admite hasta 256 bytes en UTF-8 tras pasar el texto a minúsculas y quitar los espacios. El modelo de lectura está pensado para inglés. **Literal text** muestra los caracteres normalizados. La app identifica por separado las sugerencias de separación de palabras.

Sin contraseña, el mensaje queda sin cifrar. La presencia de un mensaje puede detectarse y una imagen modificada puede dejar de ser legible. [Privacidad, límites y comunicación de incidencias](SECURITY.md).

## Proyecto

La [aplicación Flutter](app/) usa el [motor Rust](core/) y los [modelos incluidos](core/resources/). Puedes compilarla sin descargar fotos de entrenamiento. Consulta el [registro de cambios](CHANGELOG.md) y los [avisos de terceros](NOTICE.md).

El código original se distribuye bajo [PolyForm Noncommercial 1.0.0](LICENSE.md).
