# flutter_local_notifications menyimpan detail notifikasi lewat GSON;
# tanpa aturan ini R8 (aktif di build release) bisa membuang/mengacak
# kelas yang dibutuhkan. Sumber: README flutter_local_notifications &
# https://github.com/google/gson/blob/main/examples/android-proguard-example/proguard.cfg
-keep class com.dexterous.** { *; }

-keepattributes Signature
-keepattributes *Annotation*
-dontwarn sun.misc.**
-keep class * extends com.google.gson.TypeAdapter
-keep class * implements com.google.gson.TypeAdapterFactory
-keep class * implements com.google.gson.JsonSerializer
-keep class * implements com.google.gson.JsonDeserializer
-keepclassmembers,allowobfuscation class * {
  @com.google.gson.annotations.SerializedName <fields>;
}
-keep,allowobfuscation,allowshrinking class com.google.gson.reflect.TypeToken
-keep,allowobfuscation,allowshrinking class * extends com.google.gson.reflect.TypeToken
