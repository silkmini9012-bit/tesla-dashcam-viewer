#!/bin/bash
set -e
cd fate-foundry-godot
cat assets.tar.xz.b64.part* | base64 -d | tar -xJf -
cd ..
yes | "$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager" --licenses || true
"$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager" "platform-tools" "build-tools;36.1.0" "platforms;android-36" "ndk;29.0.14206865" "cmake;3.22.1"
curl -L -o godot.zip https://github.com/godotengine/godot/releases/download/4.8-stable/Godot_v4.8-stable_linux.x86_64.zip
unzip -o godot.zip
chmod +x Godot_v4.8-stable_linux.x86_64
curl -L -o templates.tpz https://github.com/godotengine/godot/releases/download/4.8-stable/Godot_v4.8-stable_export_templates.tpz
mkdir -p ~/.local/share/godot/export_templates/4.8.stable
unzip -o -j templates.tpz -d ~/.local/share/godot/export_templates/4.8.stable
mkdir -p ~/.config/godot
cat > ~/.config/godot/editor_settings-4.8.tres <<EOT
[gd_resource type="EditorSettings" format=3]
[resource]
export/android/java_sdk_path = "$JAVA_HOME"
export/android/android_sdk_path = "$ANDROID_HOME"
export/android/debug_keystore = "$PWD/fate-foundry-godot/keystore/fatefoundry.p12"
export/android/debug_keystore_user = "fatefoundry"
export/android/debug_keystore_pass = "android"
EOT
./Godot_v4.8-stable_linux.x86_64 --headless --path fate-foundry-godot --import || true
mkdir -p app/build/outputs/apk/debug
./Godot_v4.8-stable_linux.x86_64 --headless --path fate-foundry-godot --export-debug "Android" "$PWD/app/build/outputs/apk/debug/app-debug.apk"
ls -lh app/build/outputs/apk/debug/
test -s app/build/outputs/apk/debug/app-debug.apk
