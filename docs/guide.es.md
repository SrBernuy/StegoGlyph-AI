# Instalación y uso de StegoGlyph

[English](guide.md) · [Inicio](../README.es.md) · [Descargar 1.0.1](https://github.com/SrBernuy/StegoGlyph-AI/releases/tag/v1.0.1)

## Instalar

- **Windows x64** — Extrae el [ZIP portátil](https://github.com/SrBernuy/StegoGlyph-AI/releases/download/v1.0.1/StegoGlyph-1.0.1-Windows-x64.zip) y abre `stegoglyph.exe` desde esa carpeta. Mantén juntos los archivos DLL y la carpeta de datos. El ejecutable carece de firma Authenticode. Si Windows indica que falta Visual C++, instala el [redistribuible de Microsoft x64](https://aka.ms/vs/17/release/vc_redist.x64.exe).
- **Android 7 o posterior en ARM64** — Abre el [APK firmado](https://github.com/SrBernuy/StegoGlyph-AI/releases/download/v1.0.1/StegoGlyph-1.0.1-Android-arm64.apk) con el instalador de Android. La versión de pruebas 14.1 tenía otra firma. Si la tienes instalada, guarda primero tus PNG en otra carpeta. Android podría pedirte desinstalar esa versión de pruebas.
- **iPhone con iOS 15 o posterior** — Descarga el [IPA sin firmar](https://github.com/SrBernuy/StegoGlyph-AI/releases/download/v1.0.1/StegoGlyph-1.0.1-iOS-unsigned.ipa). Usa tu método de firma y aprovisionamiento de confianza antes de instalarlo en el dispositivo.

En Windows puedes comprobar la descarga con `Get-FileHash -Algorithm SHA256 .\archivo` sustituyendo el nombre por el archivo real. Compara el resultado con [SHA256SUMS.txt](https://github.com/SrBernuy/StegoGlyph-AI/releases/download/v1.0.1/SHA256SUMS.txt) antes de firmar o instalar.

## Guardar un mensaje

1. En **Encode → Choose image**, elige una foto. En iOS puedes usar **Photo library** o **Files**.
2. Escribe un mensaje en inglés. El contador mide entre 1 y 256 bytes en UTF-8 tras pasar el texto a minúsculas y quitar los espacios. La vista de lectura reduce los espacios consecutivos y saltos de línea a un separador.
3. Añade una contraseña para cifrar el mensaje. Si dejas el campo en blanco, cualquier persona con un lector compatible podrá leerlo.
4. Pulsa **Encode image** y después **Save PNG**. Guarda la copia por separado y envíala como archivo adjunto para conservar los píxeles.

## Leer un mensaje

1. Abre **Decode → Choose image** y elige el archivo recibido. Basta con esa imagen.
2. Solo si la aplicación detecta un mensaje protegido aparecerá la contraseña. Respeta las mayúsculas de la clave y pulsa **Decode image**.
3. **Copy message** copia la lectura con formato. **Literal text** muestra los caracteres normalizados. La separación sugerida puede contener errores.

Prueba el [ejemplo abierto](https://github.com/SrBernuy/StegoGlyph-AI/releases/download/v1.0.0/StegoGlyph-1.0.0-Open.png) y el [ejemplo protegido](https://github.com/SrBernuy/StegoGlyph-AI/releases/download/v1.0.0/StegoGlyph-1.0.0-Protected.png) con la contraseña de demostración `demo`. Ambos contienen **Meet me by the lake at sunset.**

## Solución de problemas

| Síntoma | Qué hacer |
| --- | --- |
| No se encontró un mensaje V14 | Prueba el PNG guardado antes de editarlo o redimensionarlo. Las imágenes de V13.1 requieren su lector. |
| Falló la verificación | Comprueba la clave y vuelve a probar con el archivo original. La app mantiene oculto el texto que no logra verificar. |
| Memoria insuficiente | Cierra otras aplicaciones y vuelve a intentarlo. Al codificar puedes elegir una foto más pequeña. |
| Foto incompatible | Usa una foto estática PNG, JPEG o HEIC compatible. La proporción debe estar entre 1∶3 y 3∶1. El máximo de 50 MP y 128 MiB puede reducirse según la memoria disponible. |

El PNG generado tiene 1024 píxeles en el lado corto. Desde la versión 1.0.1, **Decode** también acepta fotos redimensionadas. Prueba varias dimensiones en memoria y compensa parte del desenfoque sin alterar el archivo recibido. Si falla, pide el PNG codificado como documento o archivo. La compresión puede haber eliminado información necesaria para leerlo. Consulta [privacidad y límites](../SECURITY.md).
