#!/bin/bash
set -euo pipefail

echo "==> Setting up Inference VM"

sudo apt update
sudo apt install -y python3 python3-pip python3-venv git

git clone https://github.com/Alchemyst-ai/hiring.git || true

cd ~/hiring/may-2026/devops/quickstart/workers/inference-worker

python3 -m venv venv
source venv/bin/activate

pip install -r requirements.txt

# TinyLlama compatibility fix
pip uninstall -y gguf || true
pip install "numpy<2"

echo "==> Inference VM setup complete"