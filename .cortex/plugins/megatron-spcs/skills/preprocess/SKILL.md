---
name: preprocess
description: "Run Megatron-LM data preprocessing to tokenize JSONL corpus into binary format. Triggers: preprocess data, tokenize corpus, prepare training data, run preprocessing, convert jsonl."
---

# Megatron-LM Preprocessing Skill

Tokenize raw JSONL text corpus into Megatron binary format (.bin + .idx).

## Workflow

### 1. Check raw data exists on stage

```sql
LIST @MEGATRON_DB.TRAINING.RAW_DATA_STAGE;
```

Look for `indonesian_fintech_corpus.jsonl` or another JSONL file.

### 2. Clear old processed data

```sql
REMOVE @MEGATRON_DB.TRAINING.PROCESSED_DATA_STAGE;
```

### 3. Submit preprocessing job

```sql
DROP SERVICE IF EXISTS MEGATRON_DB.TRAINING.MEGATRON_PREPROCESS_JOB;
EXECUTE JOB SERVICE
  IN COMPUTE POOL MEGATRON_GPU_POOL
  FROM @MEGATRON_DB.TRAINING.SPECS_STAGE SPECIFICATION_FILE = 'preprocess_spec.yaml'
  NAME = MEGATRON_DB.TRAINING.MEGATRON_PREPROCESS_JOB
  ASYNC = TRUE
  EXTERNAL_ACCESS_INTEGRATIONS = (MEGATRON_EAI);
```

### 4. Monitor until done

```sql
SELECT SYSTEM$GET_SERVICE_STATUS('MEGATRON_DB.TRAINING.MEGATRON_PREPROCESS_JOB');
```

### 5. Verify output

```sql
LIST @MEGATRON_DB.TRAINING.PROCESSED_DATA_STAGE;
```

Should show `corpus_text_document.bin` and `corpus_text_document.idx`.

## Input Format

Raw data must be JSONL with a `text` field per line:

```json
{"text": "Your training document text here..."}
```

## Uploading New Data

```bash
snow stage copy /path/to/my_corpus.jsonl @MEGATRON_DB.TRAINING.RAW_DATA_STAGE --overwrite
```

Then update `preprocess_spec.yaml` to point to the new filename.

## Memory Protocol (MANDATORY)

Before starting:
1. Read `/memories/megatron_lm_spcs.md` — check if preprocessing was already completed
2. Verify raw data exists on stage before submitting

After submitting:
1. Write to `/memories/megatron_lm_spcs.md`: job name, input file, timestamp
2. Suggest `/megatron-spcs:monitor` to check progress

On failure:
1. Query event table for error context
2. Common issue: missing tokenizer deps — check if `pip install transformers tokenizers` is in spec
3. Append diagnosis to memory file
