#!/usr/bin/env bash
# 生成 Android 正式版签名密钥库（JKS）与 key.properties。
# 默认：Flutter 项目下密钥库放 android/<name>-release.jks，key.properties 放项目根目录。
set -euo pipefail

usage() {
  cat <<'EOF'
用法: generate_android_jks.sh [选项]

选项:
  --project DIR          项目根目录（默认当前目录）
  --alias NAME           密钥别名（默认 release）
  --name NAME            密钥库文件名前缀（默认与 alias 相同），产物 <name>-release.jks
  --password PASS        指定 store/key 密码（默认生成 24 位字母数字随机密码）
  --validity DAYS        有效期天数（默认 10000）
  --keysize BITS         RSA 密钥长度（默认 4096）
  --dname STR            证书主体（默认 CN=<name>, OU=Mobile, O=<name>, C=US）
  --location auto|android|root
                         密钥库位置（默认 auto：存在 android/ 目录则放 android/，否则项目根）
  --key-properties FILE  key.properties 输出路径（默认 <project>/key.properties）
  -h, --help             显示帮助
EOF
}

PROJECT_DIR="$(pwd)"
ALIAS="release"
NAME=""
PASSWORD=""
VALIDITY=10000
KEYSIZE=4096
DNAME=""
LOCATION="auto"
KEY_PROPERTIES=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --project) PROJECT_DIR="$2"; shift 2 ;;
    --alias) ALIAS="$2"; shift 2 ;;
    --name) NAME="$2"; shift 2 ;;
    --password) PASSWORD="$2"; shift 2 ;;
    --validity) VALIDITY="$2"; shift 2 ;;
    --keysize) KEYSIZE="$2"; shift 2 ;;
    --dname) DNAME="$2"; shift 2 ;;
    --location) LOCATION="$2"; shift 2 ;;
    --key-properties) KEY_PROPERTIES="$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "未知参数: $1" >&2; usage; exit 1 ;;
  esac
done

PROJECT_DIR="$(cd "$PROJECT_DIR" && pwd)"
[[ -n "$NAME" ]] || NAME="$ALIAS"
[[ -n "$DNAME" ]] || DNAME="CN=${NAME}, OU=Mobile, O=${NAME}, C=US"

if [[ "$LOCATION" == "auto" ]]; then
  if [[ -d "$PROJECT_DIR/android" ]]; then LOCATION="android"; else LOCATION="root"; fi
fi
case "$LOCATION" in
  android) KS_DIR="$PROJECT_DIR/android" ;;
  root) KS_DIR="$PROJECT_DIR" ;;
  *) echo "--location 只能是 auto|android|root" >&2; exit 1 ;;
esac

KEYSTORE="$KS_DIR/${NAME}-release.jks"
[[ -n "$KEY_PROPERTIES" ]] || KEY_PROPERTIES="$PROJECT_DIR/key.properties"

if [[ -e "$KEYSTORE" ]]; then
  echo "密钥库已存在，拒绝覆盖: $KEYSTORE" >&2
  exit 1
fi
if [[ -e "$KEY_PROPERTIES" ]]; then
  echo "key.properties 已存在，拒绝覆盖: $KEY_PROPERTIES" >&2
  exit 1
fi

# 找到能真正运行的 keytool（macOS 的 /usr/bin/keytool 可能只是找不到 Java 的壳）。
KEYTOOL_BIN="${KEYTOOL:-}"
if [[ -z "$KEYTOOL_BIN" ]]; then
  for candidate in \
    "$(command -v keytool 2>/dev/null || true)" \
    "/Applications/Android Studio.app/Contents/jbr/Contents/Home/bin/keytool" \
    "$HOME/Applications/Android Studio.app/Contents/jbr/Contents/Home/bin/keytool"; do
    if [[ -n "$candidate" && -x "$candidate" ]] && "$candidate" -help >/dev/null 2>&1; then
      KEYTOOL_BIN="$candidate"
      break
    fi
  done
fi
if [[ -z "$KEYTOOL_BIN" ]]; then
  echo "找不到可用的 keytool，请安装 JDK 或 Android Studio，并通过 KEYTOOL=/path/to/keytool 指定。" >&2
  exit 1
fi

if [[ -z "$PASSWORD" ]]; then
  if command -v python3 >/dev/null 2>&1; then
    PASSWORD="$(python3 -c 'import secrets,string; print("".join(secrets.choice(string.ascii_letters+string.digits) for _ in range(24)))')"
  else
    PASSWORD="$(openssl rand -hex 12)"
  fi
fi

mkdir -p "$KS_DIR"
"$KEYTOOL_BIN" -genkeypair -v \
  -keystore "$KEYSTORE" \
  -storetype JKS \
  -alias "$ALIAS" \
  -keyalg RSA \
  -keysize "$KEYSIZE" \
  -validity "$VALIDITY" \
  -storepass "$PASSWORD" \
  -keypass "$PASSWORD" \
  -dname "$DNAME"

chmod 600 "$KEYSTORE"

# storeFile 由 Gradle 的 file(...) 相对 android/app 模块解析。
STORE_FILE_REL="$KEYSTORE"
if [[ -d "$PROJECT_DIR/android/app" ]] && command -v python3 >/dev/null 2>&1; then
  STORE_FILE_REL="$(python3 -c 'import os,sys; print(os.path.relpath(sys.argv[1], sys.argv[2]))' "$KEYSTORE" "$PROJECT_DIR/android/app")"
fi

umask 077
cat > "$KEY_PROPERTIES" <<EOF
storePassword=${PASSWORD}
keyPassword=${PASSWORD}
keyAlias=${ALIAS}
storeFile=${STORE_FILE_REL}
EOF
chmod 600 "$KEY_PROPERTIES"

echo
echo "===== 签名信息（请立即备份密钥库与密码） ====="
echo "keytool:        $KEYTOOL_BIN"
echo "keystore:       $KEYSTORE"
echo "key.properties: $KEY_PROPERTIES"
echo "alias:          $ALIAS"
echo "storeFile:      $STORE_FILE_REL"
echo "password:       $PASSWORD"
echo "validity:       $VALIDITY 天"
"$KEYTOOL_BIN" -list -v -keystore "$KEYSTORE" -storepass "$PASSWORD" 2>/dev/null \
  | grep -E "SHA256:|Valid|有效期|所有者|Owner" || true
echo
echo "下一步：按 SKILL.md 在 android/app/build.gradle.kts 接入 signingConfigs.release，"
echo "然后运行 ./gradlew :app:signingReport 验证。"
