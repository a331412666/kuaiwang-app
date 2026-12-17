# JNI entry points are resolved by exact Java class and method names.
-keep class com.kuaiwang.NativeEngine {
    *;
}
-keepclasseswithmembernames class * {
    native <methods>;
}

# Android instantiates these components from the manifest. Keep the service's
# @Keep callbacks as their names are also resolved by Rust through JNI.
-keep class com.kuaiwang.MainActivity { *; }
-keep class com.kuaiwang.KuaiwangVpnService { *; }
-keep @androidx.annotation.Keep class * { *; }
-keepclassmembers class * {
    @androidx.annotation.Keep <methods>;
}
