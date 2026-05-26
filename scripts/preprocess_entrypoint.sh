#!/bin/bash
set -euo pipefail

INPUT_FILE=${INPUT_FILE:-"/data/raw/corpus.jsonl"}
OUTPUT_PREFIX=${OUTPUT_PREFIX:-"/data/processed/corpus"}
VOCAB_FILE=${VOCAB_FILE:-"/vocab/gpt2-vocab.json"}
MERGE_FILE=${MERGE_FILE:-"/vocab/gpt2-merges.txt"}
NUM_WORKERS=${NUM_WORKERS:-4}

echo "=== Megatron-LM Data Preprocessing ==="
echo "Input:  ${INPUT_FILE}"
echo "Output: ${OUTPUT_PREFIX}"
echo "======================================="

python /workspace/Megatron-LM/tools/preprocess_data.py \
  --input "${INPUT_FILE}" \
  --output-prefix "${OUTPUT_PREFIX}" \
  --tokenizer-type GPT2BPETokenizer \
  --vocab-file "${VOCAB_FILE}" \
  --merge-file "${MERGE_FILE}" \
  --workers "${NUM_WORKERS}" \
  --append-eod

echo "=== Preprocessing Complete ==="
ls -lah "${OUTPUT_PREFIX}"*
