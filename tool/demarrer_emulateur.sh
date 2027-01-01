#!/usr/bin/env bash
# Démarre un émulateur Android sans écran (CI, machine Linux avec KVM).
set -euo pipefail

image="system-images;android-36;google_apis;x86_64"
export ANDROID_AVD_HOME="$HOME/.android/avd"
mkdir -p "$ANDROID_AVD_HOME"
outils="$ANDROID_HOME/cmdline-tools/latest/bin"

echo 'KERNEL=="kvm", GROUP="kvm", MODE="0666", OPTIONS+="static_node=kvm"' | sudo tee /etc/udev/rules.d/99-kvm4all.rules
sudo udevadm control --reload-rules
sudo udevadm trigger --name-match=kvm

(yes || true) | "$outils/sdkmanager" --install emulator platform-tools "$image" > /dev/null
echo no | "$outils/avdmanager" create avd --force -n essai -k "$image" --device pixel_7
# Une fausse carte son permet d'enregistrer ce que l'appli joue vraiment.
son="-no-audio"
if pulseaudio --start --exit-idle-time=-1 && pactl load-module module-null-sink sink_name=essai > /dev/null; then
  pactl set-default-sink essai
  son="-audio pa"
fi
nohup "$ANDROID_HOME/emulator/emulator" -avd essai -no-window $son -no-boot-anim \
  -no-snapshot -gpu swiftshader_indirect -memory 4096 > "${RUNNER_TEMP:-/tmp}/emulateur.log" 2>&1 &

if ! timeout 420 "$ANDROID_HOME/platform-tools/adb" wait-for-device shell \
  'while [ "$(getprop sys.boot_completed)" != 1 ]; do sleep 2; done'; then
  tail -40 "${RUNNER_TEMP:-/tmp}/emulateur.log"
  exit 1
fi
echo "Émulateur prêt"
