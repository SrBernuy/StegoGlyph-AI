# Privacy and security

## English

The app processes the selected photo and message on the device. It includes no analytics service or user account. Your file provider may sync files. A system picker may cache a temporary copy. Screenshots, keyboard history, exported photos and clipboard entries are controlled by your device and other apps.

A password enables Argon2id and AES-256-SIV authentication and encryption for the **message**. The picture remains visible. Without a password, the checksum detects accidental damage and anyone with a compatible reader can read the message. There is no password recovery service.

The V14 header can reveal the format and the protection flag. Changes in image statistics can be detectable. StegoGlyph makes no guarantee of undetectability. The software has undergone functional checks, without an independent security audit. Cropping, editing, transcoding or resizing may prevent recovery.

For a security report, use **Security → Report a vulnerability** on GitHub if available. Otherwise open an issue requesting a private channel without disclosing sensitive details. Include the version and operating system. Never post passwords, personal photos or private messages.

## Español

La aplicación procesa la imagen y el texto en el dispositivo y no incluye analítica ni cuenta de usuario. El proveedor de archivos puede sincronizar los datos y el selector puede crear una copia temporal. El sistema y otras aplicaciones controlan el portapapeles, el teclado y las capturas.

La contraseña activa Argon2id y AES-256-SIV para proteger el **mensaje**. La fotografía sigue siendo visible. Sin contraseña solo se comprueba la integridad frente a daños accidentales y cualquiera con un lector compatible puede leer el texto. No existe un servicio de recuperación de contraseñas.

La cabecera V14 puede revelar el formato y el uso de contraseña. El análisis estadístico puede detectar cambios. Las pruebas funcionales no garantizan la indetectabilidad ni constituyen una auditoría independiente. Los recortes, la edición, el cambio de tamaño o la conversión de formato pueden impedir recuperar el texto.

Para comunicar un fallo utiliza **Security → Report a vulnerability** si está disponible. Si falta esa opción, abre una incidencia solicitando un canal privado sin publicar el fallo. Indica la versión y el sistema. Evita adjuntar contraseñas, fotos personales o mensajes privados.
