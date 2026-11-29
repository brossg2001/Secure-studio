#!/usr/bin/env bash
# Run ON the VM after first boot. Installs ComfyUI onto the persistent disk so it survives teardown.
set -euo pipefail

DATA=/mnt/data
mountpoint -q "$DATA" || { echo "ERROR: $DATA is not mounted"; exit 1; }

if [ ! -d "$DATA/ComfyUI" ]; then
  git clone https://github.com/comfyanonymous/ComfyUI.git "$DATA/ComfyUI"
fi

cd "$DATA/ComfyUI"
python3 -m venv venv
source venv/bin/activate
pip install --upgrade pip
pip install -r requirements.txt

echo
echo "Done. Start ComfyUI with:"
echo "  cd $DATA/ComfyUI && source venv/bin/activate && python main.py --listen 127.0.0.1 --port 8188"
echo "Put model files under $DATA/ComfyUI/models/ (diffusion_models, text_encoders, vae)."
