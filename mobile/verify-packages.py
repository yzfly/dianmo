"""Verify keyboard extension isolation and opt-in Android/iOS package contents."""
import os
import plistlib
import subprocess
import sys
from pathlib import Path
from zipfile import ZipFile

dist = Path(sys.argv[1] if len(sys.argv) > 1 else "dist")
sdk = Path(os.environ.get("ANDROID_HOME", Path.home() / "android-sdk"))
tools = sdk / "build-tools/36.0.0"
models = {"conv_frontend.onnx", "decoder.int8.onnx", "encoder.int8.onnx",
          "tokenizer/merges.txt", "tokenizer/tokenizer_config.json", "tokenizer/vocab.json"}
for variant in ("basic", "voice"):
    voice = variant == "voice"
    apk = dist / f"Dianmo-{variant}.apk"
    subprocess.run([tools / "apksigner", "verify", apk], check=True)
    permissions = subprocess.check_output([tools / "aapt", "dump", "permissions", apk])
    assert b"android.permission.INTERNET" not in permissions
    assert (b"android.permission.RECORD_AUDIO" in permissions) == voice
    with ZipFile(apk) as z:
        assert z.getinfo("assets/dict.bin").file_size > 0
        for abi in ("arm64-v8a", "x86_64", "armeabi-v7a", "x86"):
            assert f"lib/{abi}/libdianmo.so" in z.namelist()
            for lib in ("dianmo_voice", "sherpa-onnx-c-api", "onnxruntime"):
                assert (f"lib/{abi}/lib{lib}.so" in z.namelist()) == voice
        for file in models:
            assert ("assets/model/" + file in z.namelist()) == voice
    with ZipFile(dist / f"Dianmo-{variant}-unsigned.ipa") as z:
        app = "Payload/Dianmo.app/"
        ext = app + "PlugIns/Keyboard.appex/"
        host = plistlib.loads(z.read(app + "Info.plist"))
        info = plistlib.loads(z.read(ext + "Info.plist"))
        assert ("NSMicrophoneUsageDescription" in host) == voice
        assert "NSMicrophoneUsageDescription" not in info
        assert info["NSExtension"]["NSExtensionAttributes"]["RequestsOpenAccess"] is False
        assert z.getinfo(ext + "dict.bin").file_size > 0
        assert z.getinfo(ext + "Keyboard").file_size < 2_000_000
        assert all("/model/" not in name for name in z.namelist() if name.startswith(ext))
        for file in models:
            assert (app + "model/" + file in z.namelist()) == voice
    print(variant, "OK")
