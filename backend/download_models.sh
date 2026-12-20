#!/usr/bin/env bash
set -euo pipefail

# Low-Storage ML Setup (~4.5 MB total disk usage — no PyTorch or Docker needed!)
# Downloads Google AIY Vision Birds V1 (LiteRT uint8 MobileNetV2, 964 bird species)
# Pair with GEMINI_API_KEY in backend/.env for 0-MB cloud squirrel rejection & plumage notes.

mkdir -p models

echo "Downloading Google AIY Vision Birds V1 label map..."
curl -fL "https://www.gstatic.com/aihub/tfhub/labelmaps/aiy_birds_V1_labelmap.csv" \
  -o models/birds_v1_labels.csv

echo "Downloading Google AIY Vision Birds V1 LiteRT model (~4.2 MB)..."
if ! curl -fL "https://tfhub.dev/google/lite-model/aiy/vision/classifier/birds_V1/3?lite-format=tflite" \
  -o models/birds_v1.tflite; then
  echo "Primary TFHub download failed; falling back to Kaggle..."
  curl -fL "https://www.kaggle.com/api/v1/models/google/aiy/tfLite/vision-classifier-birds-v1/1/download" \
    -o models/birds_v1.tar.gz
  tar -xzf models/birds_v1.tar.gz -C models
  mv models/*.tflite models/birds_v1.tflite
  rm -f models/birds_v1.tar.gz
fi

if [ ! -s models/birds_v1.tflite ] || [ ! -s models/birds_v1_labels.csv ]; then
  echo "ERROR: Required model or label file is missing or empty!" >&2
  exit 1
fi

ls -lh models/
echo "Done! Set CLASSIFIER_BACKEND=aiy_tflite in backend/.env"
