# Megatron-LM Pre-Training on Snowpark Container Services (SPCS)

Train large transformer language models from scratch using NVIDIA Megatron-LM on Snowflake's GPU infrastructure.

## Architecture

```
Snowflake Account
├── MEGATRON_DB.TRAINING
│   ├── RAW_DATA_STAGE          ← Raw JSONL text corpus
│   ├── PROCESSED_DATA_STAGE    ← Tokenized binary (.bin/.idx)
│   ├── VOCAB_STAGE             ← GPT-2 tokenizer files
│   ├── CHECKPOINT_STAGE        ← Saved model weights
│   ├── SPECS_STAGE             ← SPCS job specifications
│   └── MEGATRON_REPO           ← Docker image repository
│
├── MEGATRON_GPU_POOL           ← GPU_NV_S (1x A10G, demo)
│   ├── Job: Preprocessing      ← preprocess_data.py
│   └── Job: Training           ← torchrun + pretrain_gpt.py
│
└── MEGATRON_EAI                ← External access (pip, HF)
```

## Pipeline

```
1. Upload raw text (JSONL)  →  @RAW_DATA_STAGE
2. Preprocessing job        →  Tokenize into .bin/.idx → @PROCESSED_DATA_STAGE
3. Training job             →  Megatron pre-training   → @CHECKPOINT_STAGE
```

## Quick Start

### Prerequisites

- Snowflake account with ACCOUNTADMIN role
- Docker Desktop installed locally
- Snowflake CLI (`snow`) installed

### Step 1: Infrastructure (already created)

All Snowflake objects were created during setup:
- Database: `MEGATRON_DB`
- Schema: `MEGATRON_DB.TRAINING`
- Compute Pool: `MEGATRON_GPU_POOL` (GPU_NV_S)
- Image Repo: `MEGATRON_DB.TRAINING.MEGATRON_REPO`
- 5 stages for data, vocab, checkpoints, specs

Or re-run: `sql/01_setup_infrastructure.sql`

### Step 2: Build and Push Docker Image

```bash
# Login to Snowflake image registry
docker login sfsenorthamerica-adrianuswest.registry.snowflakecomputing.com

# Build for linux/amd64 (required by SPCS)
docker buildx build --platform linux/amd64 \
  -t sfsenorthamerica-adrianuswest.registry.snowflakecomputing.com/megatron_db/training/megatron_repo/megatron-lm:latest \
  -f docker/Dockerfile \
  --push .
```

### Step 3: Download GPT-2 Tokenizer & Upload Data

```bash
# Download GPT-2 vocab files
curl -o /tmp/gpt2-vocab.json https://s3.amazonaws.com/models.huggingface.co/bert/gpt2-vocab.json
curl -o /tmp/gpt2-merges.txt https://s3.amazonaws.com/models.huggingface.co/bert/gpt2-merges.txt

# Upload vocab files
snow stage copy /tmp/gpt2-vocab.json @MEGATRON_DB.TRAINING.VOCAB_STAGE --overwrite
snow stage copy /tmp/gpt2-merges.txt @MEGATRON_DB.TRAINING.VOCAB_STAGE --overwrite

# Upload sample training data
snow stage copy data/sample_data.jsonl @MEGATRON_DB.TRAINING.RAW_DATA_STAGE --overwrite

# Upload spec files
snow stage copy specs/preprocess_spec.yaml @MEGATRON_DB.TRAINING.SPECS_STAGE --overwrite
snow stage copy specs/training_spec.yaml @MEGATRON_DB.TRAINING.SPECS_STAGE --overwrite
snow stage copy specs/training_spec_a100.yaml @MEGATRON_DB.TRAINING.SPECS_STAGE --overwrite
```

### Step 4: Run Preprocessing Job

```sql
EXECUTE JOB SERVICE
  IN COMPUTE POOL MEGATRON_GPU_POOL
  NAME = MEGATRON_DB.TRAINING.MEGATRON_PREPROCESS_JOB
  FROM @MEGATRON_DB.TRAINING.SPECS_STAGE
  SPECIFICATION_FILE = 'preprocess_spec.yaml'
  EXTERNAL_ACCESS_INTEGRATIONS = (MEGATRON_EAI);
```

### Step 5: Run Training Job

```sql
EXECUTE JOB SERVICE
  IN COMPUTE POOL MEGATRON_GPU_POOL
  NAME = MEGATRON_DB.TRAINING.MEGATRON_TRAIN_JOB
  FROM @MEGATRON_DB.TRAINING.SPECS_STAGE
  SPECIFICATION_FILE = 'training_spec.yaml'
  EXTERNAL_ACCESS_INTEGRATIONS = (MEGATRON_EAI);
```

### Step 6: Monitor

```sql
-- Check job status
DESCRIBE SERVICE MEGATRON_DB.TRAINING.MEGATRON_TRAIN_JOB;

-- View training logs (loss, throughput, etc.)
SELECT SYSTEM$GET_SERVICE_LOGS(
  'MEGATRON_DB.TRAINING.MEGATRON_TRAIN_JOB', '0', 'megatron-training', 100
);

-- Check saved checkpoints
LIST @MEGATRON_DB.TRAINING.CHECKPOINT_STAGE;
```

## Model Configurations

| Config | File | GPUs | Instance | Model | Params |
|---|---|---|---|---|---|
| Demo | `training_spec.yaml` | 1x A10G | GPU_NV_S | GPT-2 Small | 117M |
| Production | `training_spec_a100.yaml` | 8x A100 | GPU_NV_L | GPT-2 XL | 1.5B |

## Scaling Up

To train larger models, create a `GPU_NV_L` compute pool (8x A100, 320GB VRAM):

```sql
CREATE COMPUTE POOL MEGATRON_GPU_POOL_PROD
  MIN_NODES = 1
  MAX_NODES = 1
  INSTANCE_FAMILY = GPU_NV_L;
```

Then use `training_spec_a100.yaml` which configures:
- Tensor Parallelism = 4 (split layers across 4 GPUs)
- Pipeline Parallelism = 2 (split model into 2 stages)
- 48 layers, hidden size 1600, 25 attention heads
- Global batch size 64

## Training Data

For production use, replace `sample_data.jsonl` with your own corpus. Format: one JSON object per line with a `text` field:

```json
{"text": "Your training document text here..."}
{"text": "Another document..."}
```

Recommended datasets for pre-training:
- Company documentation, support tickets, product manuals
- The Pile (~800GB), C4 (~750GB), RedPajama (~5TB)

## Cleanup

```sql
DROP SERVICE IF EXISTS MEGATRON_DB.TRAINING.MEGATRON_TRAIN_JOB;
DROP SERVICE IF EXISTS MEGATRON_DB.TRAINING.MEGATRON_PREPROCESS_JOB;
ALTER COMPUTE POOL MEGATRON_GPU_POOL SUSPEND;
-- DROP COMPUTE POOL MEGATRON_GPU_POOL;
-- DROP DATABASE MEGATRON_DB;
```

## Cost Considerations

- `GPU_NV_S` (1x A10G): ~$X/hr (check Snowflake pricing)
- `GPU_NV_L` (8x A100): ~$XX/hr (significantly more expensive)
- Compute pool auto-suspends after 10 minutes of inactivity
- Stage storage costs for training data and checkpoints
- Always suspend/drop compute pools when not in use

## CoCo Plugin: `/megatron-spcs`

This project includes a Cortex Code plugin for managing the entire pipeline from your IDE.

### Installation

The plugin is at `.cortex/plugins/megatron-spcs/` and loads automatically in CoCo when you open this project.

### Skills

| Skill | Trigger | What it does |
|---|---|---|
| `/megatron-spcs:train` | "train megatron", "run training", "launch training job" | Submits a pre-training job to SPCS |
| `/megatron-spcs:preprocess` | "preprocess data", "tokenize corpus", "prepare training data" | Tokenizes JSONL → binary format |
| `/megatron-spcs:monitor` | "check training", "show loss", "view checkpoints" | Queries job status, loss curves, checkpoints |

### Example Usage

```
> /megatron-spcs:train
Launching Megatron-LM training: 4L/256H/4A, 500 iters on indonesian_fintech_corpus...

> /megatron-spcs:monitor
Job MEGATRON_TRAIN_JOB: DONE | Loss: 10.49 → 0.32 | Checkpoints: iter_0000250, iter_0000500
```

### Agent Guidelines (AGENTS.md)

The plugin ships with `AGENTS.md` — behavioral guidelines adapted from [Andrej Karpathy's coding principles](https://github.com/forrestchang/andrej-karpathy-skills) plus memory management patterns for long-running GPU jobs:

1. **Think before coding** — confirm params and costs before launching GPU jobs
2. **Simplicity first** — use existing specs, don't over-engineer
3. **Surgical changes** — only modify what's needed
4. **Goal-driven** — define success criteria, verify with checks
5. **Memory persistence** — write state to `/memories/` to survive context resets
6. **Error recovery** — diagnose from event table, don't auto-retry expensive jobs

## Project Structure

```
Megatron-LM-SPCS/
├── docker/Dockerfile                  # Container image definition
├── specs/
│   ├── training_spec.yaml             # Demo training job (1x A10G)
│   ├── training_spec_a100.yaml        # Production (8x A100)
│   └── preprocess_spec.yaml           # Tokenization job
├── data/
│   └── indonesian_fintech_corpus.jsonl # 689 Indonesian fintech/telco docs
├── scripts/
│   ├── train_entrypoint.sh
│   └── preprocess_entrypoint.sh
├── sql/                               # Snowflake setup scripts
├── blog-post.md                       # Medium article
├── megatron-spcs-architecture.drawio  # Architecture diagram
└── .cortex/plugins/megatron-spcs/     # CoCo plugin
    ├── .cortex-plugin/plugin.json
    ├── AGENTS.md                      # Agent behavioral guidelines
    └── skills/
        ├── train/SKILL.md
        ├── preprocess/SKILL.md
        └── monitor/SKILL.md
```
