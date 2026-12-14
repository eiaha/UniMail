-keep class unimailmobile.** { *; }
-keep class go.** { *; }
-keep class com.unimail.android.data.** { *; }
-keepattributes *Annotation*, InnerClasses, Signature
-keepclassmembers class kotlinx.serialization.json.** { *** Companion; }
-keepclasseswithmembers class * {
    public static kotlinx.serialization.KSerializer serializer();
}
-dontwarn kotlinx.serialization.**
