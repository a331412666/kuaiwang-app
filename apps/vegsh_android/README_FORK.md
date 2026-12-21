# Vegsh Android（寡网分支）

来源：上游 [Vegsh_Android](https://github.com/xiaohang666999/Vegsh_Android) 1.2.6，许可证 GPL-3.0（见本目录 `LICENSE`，未修改）。
原上游 `README.md` 保留作为归档文档，未改动。

## 本仓库的修改

- 包名 `com.vegsh.vpn` → `com.jisuanqi.zhushou`：`applicationId`、`namespace`、Kotlin 源码包名及目录（`app/src/main/java/com/jisuanqi/zhushou/`、`app/src/test/java/com/jisuanqi/zhushou/`）、`proguard-rules.pro`、`VegshVpnService` 的 5 个 `ACTION_*` 字符串常量、`FileProvider` authority（`${applicationId}.fileprovider`）。
- `core/jni_glue.c` 中 29 个 JNI 导出符号由 `Java_com_vegsh_vpn_core_NativeVpnCore_*` 同步改为 `Java_com_jisuanqi_zhushou_core_NativeVpnCore_*`，与 `core.jni_bridge.go` 的 Go 导出函数及 `NativeVpnCore.kt` 的 29 个 `external fun` 一一对应。
- 未包含预编译 `.so`（`app/src/main/jniLibs/` 已被 `.gitignore` 忽略），需按下面步骤现编。
- `strings.xml` 的 `app_name` 已改为 `计算器助手`（包名之外的显示名同步改），`core/go.mod` 的 Go 模块路径 `github.com/vegsh/vegsh-core` 未改（非 Android 包名）。
- 按 GPL-3.0 保留上游版权与许可证，本分支同样以 GPL-3.0 分发。

## 构建

```bash
# 1) Go + Android NDK 交叉编译 native 库（产物：app/src/main/jniLibs/{arm64-v8a,armeabi-v7a}/libvegshcore.so）
export ANDROID_NDK_HOME=/path/to/ndk/26.3.11579264
bash core/build_android_libs.sh

# 2) 编译 APK（需 settings.gradle.kts 里的 AGP 8.4.2 + Kotlin 1.9.24，JDK 17）
./gradlew :app:assembleRelease
```

签名：`app/build.gradle.kts` 在存在根目录 `vegsh-release.jks` 且设置了 `VEGSH_STORE_PASSWORD` / `VEGSH_KEY_ALIAS` / `VEGSH_KEY_PASSWORD` 时启用 release 签名，否则产物未签名。`local.properties`、`*.jks` 不入库。
