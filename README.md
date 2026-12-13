# Tinder Lince

Aplicación social desarrollada con Flutter y Firebase.

## Videos y Cloudinary

La app usa el preset unsigned `perfiles_preset` para subir imágenes y videos.
Confirma en Cloudinary que el preset permita cargar recursos de tipo `video`.
La app limita los videos a 100 MB porque las cargas estándar de Cloudinary
superiores a ese tamaño requieren una carga por fragmentos, que no está
implementada en el cliente.

El plan Free de Cloudinary incluye 25 créditos mensuales compartidos entre
almacenamiento, transformaciones y entrega. No hay un límite fijo de duración
de video indicado en el plan: el consumo real depende del tamaño, calidad,
transformaciones y reproducciones.

Intereses y pasatiempos comparten un catálogo en `lib/data/profile_interests.dart`.
Los perfiles existentes conservan sus valores y, al editarse, se guardan en el
campo `intereses`; el campo antiguo `pasatiempos` se elimina.

Las reglas de Firestore y los índices para publicaciones por perfil y
publicaciones donde se etiqueta a un usuario se despliegan con:

```powershell
firebase deploy --only firestore:rules,firestore:indexes --project=tinderlince
```
