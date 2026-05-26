---
name: train
description: "Launch or re-run Megatron-LM GPT pre-training on SPCS. Handles corpus generation, preprocessing, and training job submission. Triggers: train megatron, run training, start training, launch training job, pretrain model, train on indonesian data."
---

# Megatron-LM Training Skill

Launch and manage Megatron-LM pre-training jobs on Snowpark Container Services.

## Prerequisites

- Database: `MEGATRON_DB.TRAINING` must exist
- Compute pool: `MEGATRON_GPU_POOL` must exist (GPU_NV_S or larger)
- Docker image: `megatron-lm:latest` must be in `MEGATRON_REPO`
- Stages: `RAW_DATA_STAGE`, `PROCESSED_DATA_STAGE`, `VOCAB_STAGE`, `CHECKPOINT_STAGE`, `SPECS_STAGE`

## Workflow

### 1. Check infrastructure is ready

```sql
DESCRIBE COMPUTE POOL MEGATRON_GPU_POOL;
LIST @MEGATRON_DB.TRAINING.SPECS_STAGE;
LIST @MEGATRON_DB.TRAINING.PROCESSED_DATA_STAGE;
```

### 2. Clear old checkpoints (if re-training)

```sql
REMOVE @MEGATRON_DB.TRAINING.CHECKPOINT_STAGE;
```

### 3. Submit training job

```sql
DROP SERVICE IF EXISTS MEGATRON_DB.TRAINING.MEGATRON_TRAIN_JOB;
EXECUTE JOB SERVICE
  IN COMPUTE POOL MEGATRON_GPU_POOL
  FROM @MEGATRON_DB.TRAINING.SPECS_STAGE SPECIFICATION_FILE = 'training_spec.yaml'
  NAME = MEGATRON_DB.TRAINING.MEGATRON_TRAIN_JOB
  ASYNC = TRUE
  EXTERNAL_ACCESS_INTEGRATIONS = (MEGATRON_EAI);
```

### 4. Monitor until completion

```sql
SELECT SYSTEM$GET_SERVICE_STATUS('MEGATRON_DB.TRAINING.MEGATRON_TRAIN_JOB');
```

Wait for status = `DONE`.

### 5. Show training results from event table

```sql
SELECT TIMESTAMP, VALUE::STRING AS log_line
FROM observability_db.public.observability_event_table
WHERE RESOURCE_ATTRIBUTES:"snow.service.name"::STRING = 'MEGATRON_TRAIN_JOB'
  AND RECORD_TYPE = 'LOG'
  AND VALUE::STRING ILIKE '%lm loss%'
ORDER BY TIMESTAMP;
```

### 6. Verify checkpoints saved

```sql
LIST @MEGATRON_DB.TRAINING.CHECKPOINT_STAGE;
```

## Training Configuration

The training spec is at `specs/training_spec.yaml`. Key parameters:
- Model: 4 layers, 256 hidden, 4 heads (~5M params)
- Sequence length: 128
- Iterations: 500
- GPU: 1x A10G (GPU_NV_S)
- Data: Indonesian fintech/telco corpus (689 docs)

## Expected Results

- Loss: 10.49 → 0.32 (97% reduction)
- Validation perplexity: 1.29
- Training time: ~15 seconds
- Checkpoint size: ~225MB

## Memory Protocol (MANDATORY)

Before starting:
1. Read `/memories/megatron_lm_spcs.md` — check for existing job state or prior errors
2. If a previous job failed, surface the error to the user before re-running

After submitting:
1. Write to `/memories/megatron_lm_spcs.md`: job name, timestamp, parameters, data path, expected duration
2. Do NOT wait in a blocking loop — inform user and suggest `/megatron-spcs:monitor`

On failure:
1. Query event table for error lines (not GET_SERVICE_LOGS)
2. Append diagnosis to memory file
3. Ask user before retrying — GPU jobs cost credits
