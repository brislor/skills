---
name: android-jks-signing
description: 生成 Android 正式版签名密钥库（JKS）并接入 Flutter/Gradle 的 release 签名配置。当用户要求生成 jks、签名文件、正式版签名、release 签名、key.properties、signingConfig、打包正式版 APK 时使用。
metadata:
  author: 张同学
  version: "1.0.0"
---

# Android JKS 正式版签名

为 Android / Flutter 项目生成可用的正式版签名材料，并把 release 构建接入该签名。核心原则：密钥库、密码、key.properties 的路径必须与 Gradle 的解析基准一致，生成后一定用 `signingReport` 验证。

## 默认约定

除非用户另有要求，按下面这套来（已在真实 Flutter 项目验证）：

- 密钥库：`android/<name>-release.jks`（Flutter 项目）；无 `android/` 目录时放项目根目录
- 配置：项目根目录 `key.properties`
- 参数：别名 `<name>`、RSA 4096、有效期 10000 天、`-storetype JKS`
- 密码：自动生成 24 位字母数字随机串，store/key 两个密码相同（避免 properties 转义问题）
- `build.gradle.kts` 读取 `key.properties`；文件不存在时 release 回退 debug 签名，保证本地调试可打包
- 密钥库与 `key.properties` 是否入库由用户决定：要“方便团队直接打包”就放仓库并提交（仓库必须私有）；否则加入 `.gitignore` 并提醒单独分发

## 流程

### 1. 先确认两件事

- **是否已上架**：已上架应用更换签名密钥等于无法升级，必须先确认；未上架才直接生成。
- **别名 / 品牌名、存放位置、是否随仓库提交**：默认按上面的约定，用户点名了位置就按用户的（例如密钥库放 `android/`、`key.properties` 放项目根）。

### 2. 生成密钥库与 key.properties

直接运行技能目录下的脚本（不要手敲一长串 `keytool`）：

```bash
bash scripts/generate_android_jks.sh \
  --project /path/to/project \
  --alias pococo \
  --name pococo
```

常用选项：

- `--location android|root`：密钥库目录，默认 `auto`（有 `android/` 就放 `android/`）
- `--key-properties FILE`：`key.properties` 输出路径，默认项目根目录
- `--password`：指定密码，不传则自动生成
- `--dname`、`--validity`、`--keysize`：证书主体 / 有效期 / 密钥长度
- `--name` 默认等于 `--alias`，产物为 `<name>-release.jks`

脚本会拒绝覆盖已存在的密钥库或 `key.properties`，输出密码与 SHA-256 指纹；**把输出的密码与密钥库路径原样告诉用户，并提醒立即备份**。

脚本内置了 macOS 的 keytool 探测：`/usr/bin/keytool` 可能因缺 JDK 不可用，会自动回退到 Android Studio 自带 JBR 的 keytool（`/Applications/Android Studio.app/Contents/jbr/Contents/Home/bin/keytool`）。仍找不到时提示用户安装 JDK 或用 `KEYTOOL=/path/to/keytool` 指定。

### 3. 接入 `android/app/build.gradle.kts`

Flutter 项目的 `rootProject` 是 `android/`，`file(storeFile)` 相对 `android/app` 模块解析。按下面的写法接入（Kotlin DSL）：

```kotlin
import java.io.FileInputStream
import java.util.Properties

// 项目根目录（android/ 的上一级）的 key.properties
val keystorePropertiesFile = rootProject.projectDir.parentFile.resolve("key.properties")
val keystoreProperties = Properties().apply {
    if (keystorePropertiesFile.exists()) {
        FileInputStream(keystorePropertiesFile).use { load(it) }
    }
}

android {
    // ... 其他配置

    signingConfigs {
        if (keystorePropertiesFile.exists()) {
            create("release") {
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (keystorePropertiesFile.exists()) {
                signingConfigs.getByName("release")
            } else {
                // 没有 key.properties 时回退 debug 签名，仅用于本地调试打包
                signingConfigs.getByName("debug")
            }
        }
    }
}
```

要点：

- `key.properties` 在项目根时用 `rootProject.projectDir.parentFile.resolve("key.properties")`；在 `android/` 下时用 `rootProject.file("key.properties")`
- 密钥库在 `android/` 下时 `storeFile=../<name>-release.jks`（相对 `android/app`）；在项目根时是 `../../<name>-release.jks`
- 不要把 `storeFile` 写成绝对路径，否则换机器 / 换目录就失效
- 若项目里已有签名逻辑或不是 Flutter 结构，先读现有 `build.gradle(.kts)` 再改，不要盲目覆盖

### 4. 验证

```bash
cd <project>/android
JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" \
  ./gradlew :app:signingReport --console=plain -q | grep -A6 "Variant: release$"
```

预期输出 `Config: release`、`Store:` 指向生成的 jks、`Alias:` 与生成时一致。若 macOS 上找不到 Java，`JAVA_HOME` 指 Android Studio 的 JBR 即可。

### 5. 收尾提醒

- **备份**：密钥库文件 + 密码一旦丢失，已上架应用无法更新；提醒存密码管理器 / 公司密钥库
- **Play App Signing**：上架 Google Play 后建议开启，上传密钥与签名密钥分离
- **JKS 警告**：keytool 会提示 JKS 是专用格式、建议迁移 PKCS12；用户明确要 JKS 时忽略该警告即可，不要擅自改成 PKCS12
- 提交信息用 angular 前缀中文，只输出文本，不执行 `git add` / `git commit`

## 常见坑

| 现象 | 原因 / 处理 |
|---|---|
| `Unable to locate a Java Runtime` | `/usr/bin/keytool` 是空壳，改用 Android Studio JBR 的 keytool |
| `signingReport` 里 release 还是 debug keystore | `key.properties` 路径不对，或 `signingConfigs.create("release")` 没生效；检查 `keystorePropertiesFile.exists()` |
| `Keystore file not found` | `storeFile` 相对基准错了（基准是 `android/app`，不是项目根） |
| 密码含 `\`、`:`、`#` 等字符导致读取异常 | 用纯字母数字密码（脚本默认已保证） |
| 覆盖旧密钥库导致线上无法更新 | 脚本拒绝覆盖；手工操作前先确认是否已上架 |
