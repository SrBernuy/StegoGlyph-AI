<p align="center"><img src="docs/media/cover-es.png" width="100%" alt="StegoGlyph · Windows / Android / iOS"></p>

<p align="center"><a href="README.md">English</a> · <a href="README.es.md">Español</a> &nbsp; | &nbsp; <a href="docs/guide.es.md">Guía de uso</a> · <a href="https://github.com/SrBernuy/StegoGlyph-AI/releases/download/v1.0.0/StegoGlyph-1.0.0-Demo.mp4">Ver demostración</a> · <a href="https://github.com/SrBernuy/StegoGlyph-AI/releases/tag/v1.0.1">v1.0.1</a></p>

# StegoGlyph AI

**StegoGlyph es una aplicación que utiliza inteligencia artificial para mejorar la esteganografía en imágenes.** Te permite ocultar un mensaje corto en una foto y leerlo en otro dispositivo. Dos redes neuronales ayudan a adaptar los cambios a la textura de cada foto y a recuperar el mensaje. Todo se procesa en tu dispositivo.

## Descargar

| Plataforma | Descarga | Instalación |
| --- | --- | --- |
| Windows x64 | [ZIP](https://github.com/SrBernuy/StegoGlyph-AI/releases/download/v1.0.1/StegoGlyph-1.0.1-Windows-x64.zip) | Extrae la carpeta completa y abre `stegoglyph.exe`. |
| Android ARM64 | [APK](https://github.com/SrBernuy/StegoGlyph-AI/releases/download/v1.0.1/StegoGlyph-1.0.1-Android-arm64.apk) | APK firmado para instalación manual. |
| iOS 15+ | [IPA](https://github.com/SrBernuy/StegoGlyph-AI/releases/download/v1.0.1/StegoGlyph-1.0.1-iOS-unsigned.ipa) | Firma el paquete antes de instalarlo. |

[Sumas SHA-256](https://github.com/SrBernuy/StegoGlyph-AI/releases/download/v1.0.1/SHA256SUMS.txt) · [Compilar desde el código](app/README.md)

## Prueba de un minuto

1. Descarga uno de los dos ejemplos. [PNG sin contraseña](https://github.com/SrBernuy/StegoGlyph-AI/releases/download/v1.0.0/StegoGlyph-1.0.0-Open.png) · [PNG protegido](https://github.com/SrBernuy/StegoGlyph-AI/releases/download/v1.0.0/StegoGlyph-1.0.0-Protected.png)
2. En **Decode**, pulsa **Choose image** y elige el PNG. Solo el segundo ejemplo pide la contraseña de demostración `demo`.
3. Pulsa **Decode image**. Ambos deben mostrar **Meet me by the lake at sunset.**

<p align="center"><img src="docs/media/demo.gif" width="266" alt="Codificación y lectura con contraseña en StegoGlyph"></p>

Para crear una imagen, abre **Encode**, elige una fotografía y escribe tu mensaje. Pulsa **Encode image** y luego **Save PNG**. La aplicación comprueba la lectura antes de ofrecerte guardar la copia.

## Cómo funciona StegoGlyph

El método LSB básico guarda un bit del mensaje en la posición menos significativa de un canal de color de un píxel. StegoGlyph representa cada bit mediante una medida conjunta del brillo de varios píxeles. En una foto de un lago, por ejemplo, puede aprovechar la textura de los árboles y dejar el cielo liso casi intacto.

El [planificador](core/src/models.rs) combina una pequeña red neuronal con medidas de contraste y color local. El [codificador](core/src/detail.rs) prueba distintas versiones de la foto con varias calidades JPEG antes de guardar el PNG. Una segunda red ayuda a leer los bits y la corrección de errores permite reparar parte de los daños. Decode ahora intenta recuperar automáticamente las fotos redimensionadas. Para conservar el mensaje, envía el PNG como archivo. Redimensionar o volver a comprimir la imagen puede impedir la lectura.

## ¿Quién puede leer el mensaje?

**Sin contraseña, cualquiera que tenga la imagen codificada y un lector compatible puede recuperar el texto.** No necesita la foto original. La suma de comprobación sirve para detectar daños accidentales. Al añadir una contraseña se activa el [cifrado autenticado del mensaje](core/src/packet.rs). En ambos casos, un análisis estadístico puede revelar indicios de que hay información oculta. Detectar esos indicios y leer el texto son tareas distintas.

## Qué conserva

El formato V14 admite hasta 256 bytes en UTF-8 tras pasar el texto a minúsculas y quitar los espacios. El modelo de lectura está pensado para inglés. **Literal text** muestra los caracteres normalizados. La app identifica por separado las sugerencias de separación de palabras.

[Privacidad, límites y comunicación de incidencias](SECURITY.md).

## Proyecto

La [aplicación Flutter](app/) usa el [motor Rust](core/) y los [modelos incluidos](core/resources/). Puedes compilarla sin descargar fotos de entrenamiento. Consulta el [registro de cambios](CHANGELOG.md) y los [avisos de terceros](NOTICE.md).

El código original se distribuye bajo [PolyForm Noncommercial 1.0.0](LICENSE.md).
