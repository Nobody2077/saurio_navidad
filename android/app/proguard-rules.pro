# flutter_local_notifications guarda la lista de avisos programados con Gson.
# R8 borra la información de tipos genéricos y en release falla con
# "Missing type parameter" al programar o cancelar cualquier aviso.
-keep class com.dexterous.** { *; }

# Gson necesita las firmas genéricas y los TypeToken intactos.
-keepattributes Signature
-keepattributes *Annotation*
-keep class com.google.gson.reflect.TypeToken { *; }
-keep class * extends com.google.gson.reflect.TypeToken
-keep,allowobfuscation,allowshrinking class com.google.gson.reflect.TypeToken
-keep,allowobfuscation,allowshrinking class * extends com.google.gson.reflect.TypeToken
