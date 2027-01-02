#!/usr/bin/env bash
set -euo pipefail

mobile="$(cd "$(dirname "$0")/.." && pwd)"
cache="$mobile/build/tinyasr-pilot"
source="$cache/source"
package="$cache/package"
revision=82df8aaa266baacd80f54f80459028dd24e55b31
ndk="${ANDROID_NDK_HOME:?Set ANDROID_NDK_HOME to your installed Android NDK}"
cargo="${CARGO:-cargo}"
toolchain=("$ndk"/toolchains/llvm/prebuilt/*/bin/aarch64-linux-android24-clang)
test -x "${toolchain[0]}"
mkdir -p "$source" "$package/assets/tinyasr" "$package/jniLibs/arm64-v8a"

python3 - "$revision" "$source" <<'PY'
import concurrent.futures
import json
from pathlib import Path
import sys
from urllib.request import urlopen

revision, source = sys.argv[1], Path(sys.argv[2])
if not (source / ".source-ready").exists():
    endpoint = f"https://api.github.com/repos/dkaraush/tinyasr/git/trees/{revision}?recursive=1"
    with urlopen(endpoint, timeout=30) as response:
        tree = json.load(response)
    files = [
        item["path"] for item in tree["tree"]
        if item["type"] == "blob"
        and (item["path"].startswith(("src/", "include/")) or item["path"] in ["Cargo.toml", "LICENSE"])
    ]

    def download(name):
        dest = source / name
        dest.parent.mkdir(parents=True, exist_ok=True)
        url = f"https://raw.githubusercontent.com/dkaraush/tinyasr/{revision}/{name}"
        with urlopen(url, timeout=30) as response:
            dest.write_bytes(response.read())

    with concurrent.futures.ThreadPoolExecutor(max_workers=8) as pool:
        list(pool.map(download, files))
    (source / ".source-ready").write_text(revision)
PY

models=https://huggingface.co/TelegramMessenger/TinyASR/resolve/main/models
download_model() {
  local name="$1" digest="$2" output="$3"
  local compressed="$cache/$name"
  if [[ ! -f "$compressed" ]]; then
    curl -fLSs --retry 2 "$models/$name" -o "$compressed.partial"
    mv "$compressed.partial" "$compressed"
  fi
  printf '%s  %s\n' "$digest" "$compressed" | shasum -a 256 -c -
  gzip -dc "$compressed" > "$output.partial"
  mv "$output.partial" "$output"
}
download_model en-ru-uk.tzf.gz 5215d4e6c90b9c119f1267862d83833ba5b6ea9c28c5df4ebefe4265e26f2f53 "$package/assets/tinyasr/english.tzf"
download_model silero_vad.onnx.gz 4f4fd094f7d05a852d037c5c190c91fd2c0b87047f4f788da63ad7322e7fbc13 "$package/assets/tinyasr/vad.onnx"
cp "$source/LICENSE" "$package/assets/tinyasr/LICENSE"

CARGO_TARGET_AARCH64_LINUX_ANDROID_LINKER="${toolchain[0]}" \
  "$cargo" build --manifest-path "$source/Cargo.toml" --release --features c-api --target aarch64-linux-android
"${toolchain[0]}" -shared -O2 -Wl,-z,max-page-size=16384 -I "$source/include" \
  "$mobile/android/tinyasr/tinyasr_jni.c" "$source/target/aarch64-linux-android/release/libtinyasr.a" \
  -ldl -lm -o "$package/jniLibs/arm64-v8a/librecall_tinyasr.so"

cd "$mobile"
RECALL_TINYASR_PILOT_DIR="$package" flutter build apk --debug --no-pub --target-platform android-arm64 \
  --dart-define=RECALL_ANDROID_STT_PILOT=true --dart-define=RECALL_LOCAL_VOICE_REVIEW=true \
  --dart-define="RECALL_API_URL=${RECALL_API_URL:-https://recall.touchmarkdes.com}"
mkdir -p build/deliverables
cp build/app/outputs/flutter-apk/app-debug.apk build/deliverables/Recall-Android-TinyASR-Pilot.apk
