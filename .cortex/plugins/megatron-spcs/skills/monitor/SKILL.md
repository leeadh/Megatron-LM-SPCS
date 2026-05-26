---
name: monitor
description: "Monitor Megatron-LM training jobs on SPCS. Check status, view loss curves, inspect logs, list checkpoints. Triggers: check training, monitor megatron, training status, show loss, view checkpoints, megatron logs."
---

# Megatron-LM Monitor Skill

Check status of running or completed training jobs and view results.

## Quick Status Check

```sql
SELECT SYSTEM$GET_SERVICE_STATUS('MEGATRON_DB.TRAINING.MEGATRON_TRAIN_JOB');
```

Status values: `PENDING`, `READY` (running), `DONE`, `FAILED`

## View Training Loss Curve

```sql
USE WAREHOUSE COMPUTE_WH;
SELECT TIMESTAMP, VALUE::STRING AS log_line
FROM observability_db.public.observability_event_table
WHERE RESOURCE_ATTRIBUTES:"snow.service.name"::STRING = 'MEGATRON_TRAIN_JOB'
  AND RECORD_TYPE = 'LOG'
  AND VALUE::STRING ILIKE '%lm loss%'
  AND TIMESTAMP > DATEADD(day, -1, CURRENT_TIMESTAMP())
ORDER BY TIMESTAMP;
```

## List Saved Checkpoints

```sql
LIST @MEGATRON_DB.TRAINING.CHECKPOINT_STAGE;
```

## View Live Logs (while running)

```sql
SELECT SYSTEM$GET_SERVICE_LOGS('MEGATRON_DB.TRAINING.MEGATRON_TRAIN_JOB', '0', 'megatron-training', 100);
```

## Check Compute Pool

```sql
DESCRIBE COMPUTE POOL MEGATRON_GPU_POOL;
```

## Cleanup (stop and suspend)

```sql
DROP SERVICE IF EXISTS MEGATRON_DB.TRAINING.MEGATRON_TRAIN_JOB;
DROP SERVICE IF EXISTS MEGATRON_DB.TRAINING.MEGATRON_PREPROCESS_JOB;
ALTER COMPUTE POOL MEGATRON_GPU_POOL SUSPEND;
```

## Expected Training Metrics (Indonesian Fintech Corpus)

| Iteration | Loss | Perplexity |
|-----------|------|------------|
| 25 | 10.49 | - |
| 100 | 3.71 | 22.6 |
| 250 | 1.10 | - |
| 500 | 0.32 | 1.29 |

Visualize with `visualize_data` tool showing loss over iterations.

## Memory Protocol (MANDATORY)

Before checking:
1. Read `/memories/megatron_lm_spcs.md` for the expected job name and parameters
2. If no job is recorded in memory, ask user which job to monitor

After checking:
1. Update `/memories/megatron_lm_spcs.md` with current status, latest loss value, elapsed time
2. If job is DONE: record final metrics and checkpoint paths
3. If job is FAILED: extract error, write diagnosis, suggest fix

Keep context lean:
- Summarize logs ("Loss: 10.49 → 2.14 over 250 iters") — don't paste raw log lines
- Use LIMIT on event table queries
- For detailed log analysis, use `runSubagent` to avoid filling context
