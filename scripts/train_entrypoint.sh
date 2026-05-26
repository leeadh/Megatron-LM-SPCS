#!/bin/bash
set -euo pipefail

NUM_GPUS=${NUM_GPUS:-1}
TP_SIZE=${TP_SIZE:-1}
PP_SIZE=${PP_SIZE:-1}

NUM_LAYERS=${NUM_LAYERS:-12}
HIDDEN_SIZE=${HIDDEN_SIZE:-768}
NUM_ATTENTION_HEADS=${NUM_ATTENTION_HEADS:-12}
SEQ_LENGTH=${SEQ_LENGTH:-1024}
MAX_POSITION_EMBEDDINGS=${MAX_POSITION_EMBEDDINGS:-1024}

MICRO_BATCH_SIZE=${MICRO_BATCH_SIZE:-4}
GLOBAL_BATCH_SIZE=${GLOBAL_BATCH_SIZE:-8}
TRAIN_ITERS=${TRAIN_ITERS:-5000}
SAVE_INTERVAL=${SAVE_INTERVAL:-1000}
LOG_INTERVAL=${LOG_INTERVAL:-100}
EVAL_INTERVAL=${EVAL_INTERVAL:-500}
EVAL_ITERS=${EVAL_ITERS:-10}

DATA_PATH=${DATA_PATH:-"/data/processed/corpus_text_document"}
VOCAB_FILE=${VOCAB_FILE:-"/vocab/gpt2-vocab.json"}
MERGE_FILE=${MERGE_FILE:-"/vocab/gpt2-merges.txt"}
CHECKPOINT_DIR=${CHECKPOINT_DIR:-"/checkpoints"}
LR=${LR:-"6.0e-4"}

echo "=== Megatron-LM GPT Pre-Training ==="
echo "GPUs: ${NUM_GPUS} | TP: ${TP_SIZE} | PP: ${PP_SIZE}"
echo "Layers: ${NUM_LAYERS} | Hidden: ${HIDDEN_SIZE} | Heads: ${NUM_ATTENTION_HEADS}"
echo "Seq Length: ${SEQ_LENGTH} | Batch: ${MICRO_BATCH_SIZE}x${GLOBAL_BATCH_SIZE}"
echo "Data: ${DATA_PATH}"
echo "======================================"

torchrun --nproc_per_node=${NUM_GPUS} \
  /workspace/Megatron-LM/pretrain_gpt.py \
  --num-layers ${NUM_LAYERS} \
  --hidden-size ${HIDDEN_SIZE} \
  --num-attention-heads ${NUM_ATTENTION_HEADS} \
  --seq-length ${SEQ_LENGTH} \
  --max-position-embeddings ${MAX_POSITION_EMBEDDINGS} \
  --micro-batch-size ${MICRO_BATCH_SIZE} \
  --global-batch-size ${GLOBAL_BATCH_SIZE} \
  --train-iters ${TRAIN_ITERS} \
  --lr ${LR} \
  --lr-decay-iters ${TRAIN_ITERS} \
  --lr-decay-style cosine \
  --min-lr 6.0e-5 \
  --lr-warmup-fraction 0.01 \
  --weight-decay 0.1 \
  --clip-grad 1.0 \
  --fp16 \
  --no-masked-softmax-fusion \
  --transformer-impl local \
  --log-interval ${LOG_INTERVAL} \
  --save-interval ${SAVE_INTERVAL} \
  --eval-interval ${EVAL_INTERVAL} \
  --eval-iters ${EVAL_ITERS} \
  --data-path ${DATA_PATH} \
  --tokenizer-type GPT2BPETokenizer \
  --vocab-file ${VOCAB_FILE} \
  --merge-file ${MERGE_FILE} \
  --save ${CHECKPOINT_DIR} \
  --load ${CHECKPOINT_DIR} \
  --tensor-model-parallel-size ${TP_SIZE} \
  --pipeline-model-parallel-size ${PP_SIZE} \
  --split 969,30,1

echo "=== Training Complete ==="
echo "Checkpoints saved to: ${CHECKPOINT_DIR}"
