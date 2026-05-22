#!/bin/bash
set -euo pipefail

echo "==> Setting up Engine VM"

# Install dependencies
curl -fsSL https://deb.nodesource.com/setup_20.x | sudo -E bash -
sudo apt-get update
sudo apt-get install -y nodejs git

# Install iii CLI
pip3 install iii-sdk || true

# Clone repo
git clone https://github.com/Alchemyst-ai/hiring.git || true

# Install caller-worker dependencies
cd ~/hiring/may-2026/devops/quickstart/workers/caller-worker
npm install

echo "==> Engine VM setup complete"