#!/bin/sh
# Build Phonon's always-on speech server (ptts-openai-server) natively, no Docker, and install it to ~/.local/bin.
# Needs: rust (cargo), gh, and apt packages libopus-dev libmp3lame-dev pkg-config. Takes ~10-20 min on a small machine.
set -e
sudo apt-get install -y libopus-dev libmp3lame-dev pkg-config
SRC="${PHONON_SRC:-$HOME/.cache/xn-ptts}"
[ -d "$SRC" ] || gh repo clone gradium-ai/xn-ptts "$SRC" -- --depth 1
cd "$SRC"
cargo build --release -p ptts-openai-server
mkdir -p ~/.local/bin
install -m 755 target/release/ptts-openai-server ~/.local/bin/ptts-openai-server
