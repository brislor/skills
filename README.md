# skills

Personal Agent Skills collection, compatible with [skills.sh](https://www.skills.sh) and any Agent Skills-enabled tool (Claude Code, Cursor, Codex, GitHub Copilot, WorkBuddy, etc.).

## Install

```bash
# 安装全部技能
npx skills add <your-github-username>/skills

# 只安装指定技能
npx skills add <your-github-username>/skills --skill android-jks-signing

# 指定 Agent
npx skills add <your-github-username>/skills --skill android-jks-signing -a claude-code
```

## Skills

### android-jks-signing

生成 Android 正式版签名密钥库（JKS）并接入 Flutter/Gradle 的 release 签名配置：自动生成 JKS 与 `key.properties`、输出 Gradle Kotlin DSL 接入片段、用 `signingReport` 验证。

触发说法：生成 jks、生成签名文件、配置 Android 正式版签名、release 签名、key.properties、signingConfig。

## 目录结构

```text
skills/
└── android-jks-signing/
    ├── SKILL.md
    └── scripts/
        └── generate_android_jks.sh
```
